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

**Creatures that wander** (`MM6.exe`; the actors are 548-byte records from 0x56f478, laid out as in the map files):

- Fields the routines below use, by offset in the record. 0x24 `u32` flags (0x400: one of the near ones this tick).
  0x2C: a copy of the creature's 72-byte row of the monster table, in it 0x34 `u8` monster number, 0x3C `u8` movement
  type (0 short, 1 medium, 2 long, 3 global, 4 free: the "Move" column of `monsters`), 0x3E `u8` hostility now
  (4 = hostile; 0 for the peasants), 0x58 `u16` an item (0 in every map file), 0x68 `i32` speed ("Spd"). 0x78 `u16`
  radius, 0x7A height, 0x7C walking speed.
  0x7E `i16[3]` position, 0x84 `i16[3]` velocity, 0x8A `i16` yaw (0-2047, 0 = +x, towards +y), 0x8C pitch, 0x90 `i16`
  length of the current action in ticks, 0x92 `i16[3]` where it started, 0xA0 `u16` state (0 standing, 1 walking
  about, 4 dying, 5 dead, 9 fidgeting, 11 gone), 0xA4 `u16` the item it carries, 0 for none ("What a body gives"),
  0xA8 `i32` ticks into the current action. In the map files every
  actor looked at has yaw 0 and started where it stands; 0x7C is 140 and 0x68 is 8, 10, 14 or 140.
- Speed: 0x44bf50 writes radius and height from DMONLIST and 0x7C from the monster table's "Spd". The spawn routine
  (0x455910) first writes DMONLIST's `velocity`, which is 140 for every creature, and then calls it.
- Who is near (0x401290 outdoors; 0x401030 indoors was not read): every living actor whose distance to the party,
  less its radius, is under 10240, sorted by that distance; the first 30 of them that are flagged 0x8000 or pass
  the test at 0x407720 (not read) get the full routine. That limit is `cmp ebp, 0x1e` at 0x4014ff.
- Every tick (0x4017a0), an actor that is not near and has finished its action either fidgets (0x4035e0: yaw towards
  the party, state 9, for the length of its fidget frames) or stands, yaw towards the party, for 256 ticks; one
  time in two each. A near actor that has finished its action and is not hostile (0x3E is not 4, at 0x4020ad)
  walks about: the switch at 0x402635 on the movement type calls 0x403b60 with a range of 1024, 2560, 5120 or
  10240 for types 0, 1, 2 and 4 (type 3 goes to 0x4038f0, not read). What a hostile one does was not read.
- Walking about (0x403b60, range in the first stack argument): d = start - position; distance = the larger of |dx|
  and |dy| plus half the smaller; distance += range x (rand() & 15) / 16; direction = atan2 towards the start.
  If rand() % 4 is 0 it stands: state 0, velocity 0, for 128 + rand() % 128 ticks, yaw unchanged. Otherwise
  yaw = direction + rand() % 256 - 128, state 1, for 32 x distance / speed ticks (0 if the speed is 0); two times
  in a hundred it also makes its fidget sound. The yaw is set at once: there is no turning.
- Taken from what is known of this engine, not measured here: a tick is 1/128 s, and a speed is in units a second
  (so a walk covers a quarter of `distance`). How the game moves an actor along (collisions, slopes, water) was
  not read; the viewer has rules of its own for that (`godot/mm6_redux/creatures.gd`).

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

- Condition numbers in the script listings are not named, nor are skills: `Skill0`-`Skill30` are the skills in
  `skilldes.txt`'s order ("The member record", below).
- Most actor fields (the extractor decodes only name, HP, level, AC, XP, size, position and the item it carries; the ones under "Creatures
  that wander" were read off the code that uses them), most object fields, DSOUNDS type and flags,
  and DLV/DDM time data.
- `facet` and `decoration` ids in scripts are printed as stored.

Not covered: data compiled into `MM6.exe` (apart from the starting party and the menu layout, see the Godot viewer notes), save games, and the animation inside `extracted/videos` beyond standard Smacker decoding.

Defects in the original data: a few faces name textures that do not exist (`chkblkb`, `icwm043`, `drttyl`,
`li07a_b$`, `d3floor`, `flag043`) and 17 DSFT sprites were never shipped.

## Godot viewer

`tools/build_godot.py` converts maps into the assets of the Godot project in
`godot/mm6_redux`; see `godot/README.md`. What it relies on, and how sure each point is:

Checked against the data
- Doors are stored closed: every door's vertices sit exactly at the door's own offset
  arrays. `SetDoorState 1` moves them by `length` along `direction`. The delta file's
  door state (0 closed, 1 opening, 2 open, 3 closing) says where a door starts: most are
  0, but 20 doors of `d07` start open (the steps of the stairs to Melody Silver, which
  come out as the party climbs), as do 4 of `d03` and 2 of `d06`. The build marks them
  (`open` in the map's doors) and the viewer starts them moved by `length`.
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
- Which image shows which side was read off the pictures, not off the game's code: image 2
  shows a creature's right flank, so the images go on as it turns to its left, and the
  mirrored views 5-7 show its left flank. The viewer picks the view by the angle between
  the creature's heading and the direction to the camera, to the nearest eighth of a turn.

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
- Which arch (0x417960, on every map, indoors too), by the hour of the clock: `tap4`, a
  sky with stars, before 5:00 and from 21:00; `tap3`, a red sky with the sun, from 5:00;
  `tap2`, a day's sky, from 6:00; `tap1`, a lilac one, from 20:00.
- Checked: in `tap1`-`tap4` (the same arch under a dusk, day, dawn and night sky) pure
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
- Read from `MM6.exe`, the party in play (the viewer's `party.gd`):
  - The selected member: after the faces and gems (0x486840) the frame draw (0x4352e5)
    calls 0x4353f0, which puts the sprite group `aframe1` (DSFT 683-688, the pictures
    `aframe1`-`aframe6`, 69x91, one DSFT time unit each, looping) with its bottom centre
    at x = 50, 163, 276, 388 and y = 467: 5 pixels outside the 59x79 face on each side
    and 6 above and below. Nothing else marks the selected member.
  - Choosing one: four round buttons (0x41fd0b) centred at x = 52, 165, 280, 390, y =
    422, size 35 (the hit test of their shape was not read), with the keys 1-4, send
    message 0x6e (0x4200e0): the member becomes the selected one only if its recovery
    is 0 (0x42021e); the one already selected gets its character screen. Tab (an
    invisible button, 0x41fdb0) picks the next member after the selected one, round the
    party, whose recovery is 0 (0x487940). New Game selects the first (0x485fae).
  - The gems (0x486c06): for each conscious member whose recovery is 0, `buttgem`
    (green), `buttyel` or `buttred` (7x10) at (78, 378), (191, 378), (304, 378),
    (416, 378); a member who is recovering or cannot act has none (the manual's "goes
    dark"). The colour comes from two bits that the look round the creatures (0x401290
    outdoors, 0x401030 indoors) clears and sets: for every active creature within 10240
    whose Hst is not 0, its distance to the party less its radius below 307.2 sets red,
    below 5120 yellow. The distance is the game's quick one (0x445420): with the three
    sides sorted a >= b >= c, a + 11b/32 + c/4.
- Read from `MM6.exe`, the member record (the viewer keeps it in `party.gd` and works its
  numbers out in `member.gd`, again whenever the member's condition or age changes). A
  member is 0x161c bytes, the four of the party from 0x908f34:
  - +0x12 the class (byte); the stats as int16 pairs, base then bonus: Might +0x14,
    Intellect +0x18, Personality +0x1c, Endurance +0x20, Speed +0x24, Accuracy +0x28,
    Luck +0x2c; +0x30 an armour class bonus; +0x32 the level and +0x34 its bonus; +0x36
    an age bonus; +0x60 the 31 skills in `skilldes.txt`'s order, a byte each, the level
    in the low six bits and the mastery in the top two (0 Normal, 1 Expert, 2 Master;
    `global.txt` 431, 433, 432); +0xbf the known spells, a byte for each spell (+0xbf +
    spell - 1; the game reads it at 0x42c9f9, and a Book of Learning sets it at 0x459966
    if the member has the school, the skill at +0x6c + school); +0x144 the 138 items of
    the pack, 0x1c bytes each (number, enchantment, its strength, special enchantment,
    charges, flags with 2 for broken, body slot + 1); the resistances as int16 pairs,
    base then bonus: Fire +0x1254, Cold +0x1258, Electricity +0x125c, Poison +0x1260,
    Magic +0x1264; +0x1268 the member's active spells; +0x1380 its conditions; +0x1414
    hit points, +0x1418 spell points; +0x141c the year of birth; +0x1428 the items worn
    by body slot (int32, the item's place in the pack + 1): 0 the off hand, 1 the hand,
    2 the bow, 3 armour, 4 helm, 5 belt, 6 cloak, 7 gauntlets, 8 boots, 9 amulet, 10-15
    rings; +0x152e the Spellbook's page; bytes added to a blow's attack (+0x1570), its
    damage (+0x1572), a shot's attack (+0x1574), full hit points (+0x1578) and full spell
    points (+0x157a); the bits scripts note (`PlayerBit` n is bit 7 - n % 8 of the byte
    +0x1530 + n / 8).
  - A new member (0x483d90, for its class) is level 1 with 251-350 experience, born in
    1144 - rand() % 6, with its class's skills at level 1 (31 bytes by class / 3 at
    0x4c2694: 1 for a skill it has, 2 for one it can choose when it is made (0x4841de), 3
    for one it can only learn later, 0 for one no teacher offers it (0x49c86b, 0x49ca88);
    of the schools of magic a Cleric can learn Spirit, Mind, Body, Light and Dark, a
    Sorcerer Fire, Air, Water, Earth, Light and Dark, a Paladin Spirit, Mind and Body, an
    Archer Fire, Air, Water and Earth, a Druid all but Light and Dark, a Knight none; a
    Paladin starts with Sword and Spirit, an Archer Bow and Air, a Cleric Mace and Body, a
    Sorcerer Dagger and Fire; Perception a Knight, a Paladin and an Archer can choose and the
    other three learn later, and Thievery nobody can) and the first spell of each of
    their schools. The Quick Start (0x485540, then 0x485769-0x485eb1) sets the stats:
    Roderick 17 5 15 15 15 13 6 (Might, Intellect, Personality, Endurance, Accuracy,
    Speed, Luck), Alexis 14 15 5 15 17 13 6, Serena 11 7 17 15 13 11 12, Zoltan 11 17 7 15
    13 13 9; and adds skills, all at level 1, Normal: Sword, Shield, Chain, Spirit; Axe,
    Bow, Air, Perception; Mace, Mind, Body, Meditation; Dagger, Fire, Water, Meditation.
    Each weapon and armour skill gives its item (table 0x485ec0), worn in the body slot
    of its kind (bytes by `items.txt`'s Equip Stat at 0x4bf8a0; the parser 0x449090
    numbers weapon and weapon1or2 0, weapon2 1, missile 2, armor 3, shield 4, helm 5,
    belt 6, cloak 7, gauntlets 8, boots 9, ring 10, amulet 11, weaponw 12): Longsword 1,
    Wooden Shield 84, Chain Mail 71; Hand Axe 23, Crossbow 47; Mace 50; Dagger 15. Each
    magic skill teaches its school's first spell (0x485c09 and on): Roderick knows
    Spirit Arrow (45), Alexis Wizard Eye (12), Serena Meditation (56) and Cure Weakness
    (67), Zoltan Torch Light (1) and Awaken (23). It also packs a Book of Learning of each
    such school's second spell (the book of spell n is item 299 + n: 301, 312, 323 and
    so on; 0x485c1a), a random level-2 ring (0x4857d3) and, for the first member, item
    505; a Knight gets 10 Magic resistance (0x48578f). Hit points and spell points start
    full (0x485e94). The viewer leaves out the books and the rings: it has no packs.
  - A stat (0x47d960 Might, 0x47daa0 Intellect, 0x47dbe0 Personality, 0x47dd20
    Endurance, 0x47de60 Accuracy, 0x47dfa0 Speed, 0x47e0e0 Luck) = base x its share by
    age / 100 x its share by the worst condition / 100 + active spells (0x483800) +
    items (0x482e80) + its bonus. The age is the clock's year less the year of birth
    (0x4828a0), plus the age bonus (0x482920). The share by age (0x482d80) is by the band
    the age is in (int32 at 0x4c2834: below 50, 100, 150, older), 4 bytes a stat at
    0x4c2844: Might and Endurance 100 75 40 10, Intellect and Personality 100 150 100 10,
    Accuracy and Speed 100 100 40 10, Luck always 100. The share by condition is 18 bytes a
    stat at 0x4c27b4, by the worst condition (0x482d30: the order at 0x4c276c, 17 for Good): 100
    for Good, Unconscious and Dead; Afraid gives Might and Speed 120, Intellect and
    Personality 50; Insane Might 200 and Intellect 10; poison and disease 75 down to 10.
    Luck also gets 5, 20 or 10 with three kinds of hired people (0x467f30, professions
    27, 28, 47). A stat's bonus (0x482dc0): thresholds at 0x4c2860 and bonuses at
    0x4c289c (15 gives +1, 17 +2, 13 0, 11 -1, 5 -4).
  - The level (0x47d930) = level + bonus + active spells + items (5 for each with special
    enchantment 25). Full hit points (0x481ea0) = (level + Endurance bonus) x the class's
    hit points a level (bytes at 0x4c2640) + Bodybuilding (its level x (mastery + 1) x
    hit points a level, 0x483992) + items + the class's base (0x4c2630 by class / 3) +
    the hit point bonus; at least 1. Full spell points (0x482090), by the byte at
    0x482560 + class - 3: (level + the bonus of Personality for Clerics and Paladins,
    Intellect for Sorcerers and Archers, both for Druids) x spell points a level
    (0x4c2654) + Meditation (the same, 0x4839c3) + items + the base (0x4c2638) + the spell
    point bonus; below 1 it is 0; Knights have none.
  - Armour class (0x482700) = Speed bonus + the armour skills (0x483c66: for each item
    worn, the level of its Leather, Chain or Plate skill, a shield's level x (mastery +
    1), a staff's and a spear's level from Expert) + active spells + items (Mod1 + Mod2 of
    each item of kind 3-11) + the armour class bonus; below 1 it is 0.
  - Recovery (0x481a80), by the int16 of each skill group at 0x4c2750 (club 100, staff
    100, sword 90, dagger 60, axe 100, spear 80, bow 100, mace 80, blaster 30, shield 10,
    leather 10, chain 20, plate 30): for a shot the bow's; for a blow the hand's weapon's,
    or the off hand's item's when that is longer (a club's without either); plus the
    body armour's and the shield's (half at Expert, none at Master); less the Speed
    bonus, the weapon skill's level from Expert for a sword, an axe or a bow, 25 with
    Haste and 20 for a weapon of swiftness (special enchantments 41 and 59, artifacts 404
    and 405); at least 0. A blow's is then at least 30 (0x42a237).
  - A blow (0x47e270): attack = Accuracy bonus + the weapon skill (0x4839f6: the level of
    the first weapon worn in slot order, a blaster's x 3 at Master) + active spells + the
    Mod2 of the weapons in the hand and the off hand + the blow's attack bonus. Damage
    (0x47e410): the hand's weapon's dice (one die more for a spear with the off hand
    empty) and its Mod2, the same for a weapon in the off hand, each doubled against the
    creatures its slaying names and tripled one time in ten for a dagger at Master; + the
    Might bonus + the weapon skill (0x483add: an axe's or a spear's level at Master, a
    mace's from Expert) + active spells + the damage bonus; at least 1.
  - A shot (0x47e810): with a blaster (items 64, 65) in the hand, a blow's attack; else
    the Accuracy bonus + the bow skill's level (0x483be7) + active spells + the bow's Mod2
    + the shot's attack bonus. Damage (0x47ead0): the bow's dice and its Mod2, doubled by
    slaying; no Might bonus.
  - Death (0x47ff33) counts the base Endurance with what items give it, not the worked-out
    one. A blow on a member stuns it for 20 less the bonus of its worked-out Endurance
    (0x431df7). A resistance (0x47f670, by the damage kind: Magic, Fire, Electricity,
    Cold, Poison) = base + bonus + the party's active spell + items, 20 more with one kind
    of hired person (profession 37); to Energy (6) it is 0. The routine then halves the
    damage up to four times, each time rand() % (resistance + the bonus of the worked-out
    Luck + 30) >= 30, so Luck alone helps against Energy. Physical damage (0) it leaves
    alone, and unlike a creature no member is immune. The kind is the Type of the
    creature's attack (0x431d85), or of the spell that burst on the party (0x43219c).
  - The viewer keeps the record as the build exports it (`world.json` "party", the tables
    in "party_rules"; the known spells as a list of their numbers, the resistances in the
    order of `stats.txt`: Fire, Electricity, Cold, Poison, Magic) and works out the stats,
    level, hit points, spell points, armour class, recovery, blow, shot, stun and death's
    Endurance by these routines, with the active spells ("Active spells", below). What it
    does not keep yet counts 0: enchanted items and artifacts, hired people, broken items, a second weapon. The Quick
    Start party has hit points 31 31 24 24, spell points 7 7 22 22, armour class 14 0 0 0,
    recovery 120, 100 (bow 100), 81, 60, a blow's attack 2 3 1 1 and Alexis's shot 3.
- Read from `MM6.exe`, fighting in real time (the viewer's `combat.gd`, `creatures.gd`
  and `party.gd`). A tick is 1/128 s (GetTickCount ms x 128 / 1000, 0x420d70); a delay
  of n in the game's tables lasts n x 2.1333 ticks (the double at 0x4b9318), so 100 is
  1.67 s. Distances are game units (100 to a metre here).
  - The party, its record and the numbers it fights with: "the member record" above.
  - The attack (key A, or a click on a creature whose Hst is not 0: 0x42ae47, 0x420aef,
    message 0x17, routine 0x429ec0): the selected member, if it can act, attacks the
    creature under the mouse, or else the nearest one drawn within 5120 (0x42a430),
    peaceful ones too. Within 407.2 of its rim it strikes (0x430e50); further, with a bow
    it shoots an arrow (object 500, spell 100, from a third of the party's height); with
    neither it passes. Then it recovers, and the selection moves to the next member who
    is ready and has not acted this round (0x487780, one flag a member at 0x970cfc); when
    every ready one has, to the one with the highest Speed bonus (the field at +0x26, not
    the worked-out Speed), the first of those who tie (0x487895).
  - To hit (0x421cb0): rand() % (AC + 2 x attack + 30) >= AC + 15, from range class 2
    (a missile shot from 1024 units or more) 1.5 x that, from class 3 (2560 or more) 2
    x (the viewer's arrows do so, but in the game the party's have no such classes: see
    "the missile of Spirit Arrow" below). Attack = Accuracy bonus + weapon skill (melee 0x47e270, ranged 0x47e810). Damage:
    the weapon's dice (items.txt Mod1, Mod2) + the Might bonus for a blow (0x47e410),
    without it for an arrow (0x47ead0), at least 1; a Weak member's is halved (shifted
    right by one: 0x430f24 for a blow, 0x4315ba for an arrow). A creature's resistance to the kind
    (0x421dc0) takes all of it from 200 up, else halves it up to four times, each time
    rand() % (res + 30) >= 30. The status bar says "%s hits %s for %lu damage" (global.txt
    164) or "%s inflicts %lu points killing %s" (175) when Show Damage is on. A kill's
    experience is shared equally among the members who are not Unconscious, Dead,
    Stoned or Eradicated (0x421520; under "Conditions").
  - A creature that is hit (0x403730) turns hostile (Hst 4), and so does every creature
    of its kind ((number - 1) / 3; plain peasants 40, 41, 44 together) within 4096
    (0x432550). Unless it is attacking it turns to the party and staggers for its stagger
    animation, with its get-hit sound. At 0 hit points it dies (state 4, then 5) and
    the body stays until it is searched; some kinds leave none ("What a body gives").
  - A hostile creature (0x4017a0, 0x402135) deals with the party within 5120 of its rim.
    It picks its attack (0x421c50): the spell with Use%, else the second with Att%, else
    the first. A blow: within 307.2 and ready, it swings (0x404380); the blow lands when
    the swing animation ends (DSFT total time x 8 ticks) if the party is within 5152 and
    in sight (the attack queue, 0x430b50), with the attack chosen again. Not ready, it
    faces the party. Further than 307.2 it comes on at twice its Spd (units a second,
    0x4616db, at most 1000): within 1024 straight at the party for at most 32 ticks
    (0x402960), further at 45 degrees to one side for at most 128 ticks, or 256-511
    with its second attack in mind (0x402b30). A shooter shoots whenever it is ready and
    sees the party (0x403d40), and goes round the party while it recovers (0x4026e0).
    Any attack takes its Rec column x 2.1333 ticks to recover from, set as the attack's
    animation begins (0x404550) and counted down whatever it does (0x401db3). It runs when its hit
    points fall below 0.4 (Wimp), 0.2 (Normal) or 0.1 (Aggress) of its full ones; a hit
    while running stops that for good.
  - The member a creature hits (0x4219b0): of those who are not unconscious or dead, one
    of the class its Pref column names, the letters looked at in the order K, P, A, D, C,
    S, M, F (M and F compare the wrong byte, 0x421a69, and find Knights and Cavaliers);
    else any. To hit (0x421d50): rand() % (AC + 2 x level + 10) + 1 > AC + 5. Damage
    (0x446c20): the attack's dice plus the first attack's add, whichever attack it is.
    A blow stuns the member for (20 - Endurance bonus) x 2.1333 ticks and plays a sound
    of 105-107, 45 (in chain or plate) or 108-110, 44.
  - Missiles: the Miss column (0x447af9, 0x447e33) gives the object: Arrow 500, ArrowF
    (in the second attack FireAr) 510, Fire 520, Elec 530, Cold 540, Pois (Poison) 550,
    Ener 560 (590, the laser bolt, for kinds 148-150), Magic 570, Rock 580; anything
    else, which includes the second attack's "Pois", is a blow. A missile leaves from
    three quarters of the creature's height at the end of the shoot animation, aimed at
    the party where it is then, and flies straight at the object list's speed in units
    a second (0x4626b2: 6000) for its lifetime in ticks (768), but hits nothing beyond
    5020 units from where it started (0x45c754). Only arrows and laser bolts roll to hit
    the party; anything else always hits.
  - A member (0x47fee0): below 1 hit point it is Unconscious, and Dead when its hit
    points and Endurance together are below 1 or its hit points are down to minus its
    full ones (0x488793); each with the time of the blow (under "Conditions"). Neither
    can act, be chosen or be hit, nor has a gem. The
    health bar (0x417c10) is `hitsfull` above half (40 + (r - 0.5) x 76 high), `hitshalf`
    down to a quarter (19 + (r - 0.25) x 84), `hitsqtr` below (r x 76), none at 0; the
    face is the worst condition's (under "Conditions"): expression 11 (`<face>11`) while
    unconscious, `dead` when dead.
  - The whole party down (0x488b1b, then 0x453ce3): the "losegame" video, a week passes,
    the gold is lost (half kept with Guardian Angel), every condition and buff is cleared,
    each member has 1 hit point (more with an Expert's or a Master's Guardian Angel; see
    "Active spells"), spell points stay, the first is selected, and the party stands in New
    Sorpigal at (-9728, -11319, 160) facing north, with global.txt 524.
  - A body (0x421670) is searched with a click (or Space) from within 512: the gold of
    its Treasure column ("[P%][NdS][+LkKIND]", parser 0x446fbe), rolled then, and the
    item it carries, or else with P% an item of level k; and the body is gone ("What a
    body gives").
- Spells, read from `MM6.exe`: Fireball and Meteor Shower, spells' missiles, and what
  missiles do when they stop:
  - A spell's missile is the object in the table of int32 by spell number at 0x4bdbd4
    (read at 0x43ec3d): Fireball (6) 1050, Meteor Shower (9) 1080. Its sound is the int16
    at 0x4c28e0 + 2 x spell, played when it is cast (0x43f99c: 10050, 10080); the next
    one (+ 1) is played where it stops (0x45d99c: 10051, 10081). All 99 spells have an
    object number and a sound, but 47 have no such object in the list: they have no
    missile.
  - Objects fly at their speed in units a second (0x4626b2). One without the object list's
    flag 0x20 falls as well: its upward speed loses 5 units a second every tick (0x4625b2),
    640 units a second each second. Of the missiles only the meteor (flags 340), Ice Blast's
    shards and those of Sparks, Starburst, Rock Blast and Death Blossom fall; the Fireball
    (372) and the creatures' missiles (116) do not.
    Outdoors those that do not fall skip the test against the ground (0x4624d0): only
    models, actors and the end of their time stop them. The viewer stops them at the
    ground too, but for Toxic Cloud's.
  - A missile meets an actor only if the actor's middle lies ahead of it by 1 unit or more
    along its way (0x45ef1e), so one that starts within an actor can still meet it.
  - Where a missile stops (0x45c670, switch on its object at 0x45c7a1) it becomes the next
    object of the list, its number + 1 (0x45c88a, 0x45c996, 0x45d4dd), when that is an
    explosion, which lasts as long as its pictures: the creatures' missiles 520-580 do so
    after their hit (0x45c87d), arrows (500, 510) do not. A meteor (and Starburst, 2100)
    passes through creatures (0x45c984: a hit on an actor, type 3, is ignored) and bursts
    on the ground or a wall; a Fireball bursts on what it meets first.
  - A Fireball or a meteor that bursts stops and puts an attack in the attack list
    (0x4d6164 and on) with its place and a reach of 512 (0x45d584, 0x45ca3d). The list is
    worked through by 0x430b50: the party is hit if it is within reach + 32 and sees the
    place (0x4080c0); an attack from an object then hits every member who is not dead,
    stoned or eradicated (conditions 14-16 at member + 0x1380 + 8 x n), each with its own
    roll. Every actor that can be hit (0x409170) whose middle (z + height / 2) is within
    reach + its radius, and that sees the place from z + 50, is hurt (0x430e50 -> 0x431473;
    the sight test 0x4080c0 looks at a dungeon's faces, or outdoors at the faces of the
    models near the line (the list 0x629880), never at the ground, which shields nobody):
    the spell's damage (0x47f0a0: Fireball rand() % 6 + 1 for each point of skill,
    0x47f10a; a meteor 8 + skill, 0x47f165), halved if the caster is Weak (0x4318d4), less the
    actor's resistance to the spell's kind (0x481a60, 0x421dc0). The status bar says
    "%s hits %s for %lu points" (global.txt 134) with the spell's name, if Show Damage is
    on. The actor is then pushed (0x431989): its speed (int16 at actor + 0x84, 0x86, 0x88)
    is set to the unit vector from the burst to its middle x min(20 x damage / its full
    hit points, 10) x 50 units a second. An actor's speed is multiplied by 55000 / 65536
    every frame (0x461855, 0x460ad0), and it falls by the same 5 units a second a tick
    (0x460b23).
  - Meteor Shower (here the script command's version, 0x43edc6): 8, 12 or 16 meteors for
    Normal, Expert or Master; indoors (0x6107d4 = 1) nothing is cast (global.txt 491 is
    "Can't cast Meteor Shower indoors!"). All start straight above the target, 2500 units
    higher plus rand() % 1000, at the meteor's speed (1000); the first is aimed at the
    target, each of the others at a spot rand() % 1024 - 512 beside it in x and y. A
    member's (0x423d39) is the same; its target is the creature's feet, or with no target
    the point 2048 units before the party, by its yaw alone, at the height of its feet
    (0x423ddd).
- Spells, read from `MM6.exe`: a member's cast (0x422510 puts it in a queue, 0x422580 works it):
  - The target is the creature under the mouse if it can be hit, else the nearest one in
    view within 5120 units (0x42a430), as for an attack; but a spell passes over those whose
    hostility is 0 (0x422700 passes 1, an attack 0 at 0x42a019). With none the missile goes
    straight ahead.
  - The mastery is the school's skill byte's: 0x80 Master, 0x40 Expert, else Normal. What a
    spell costs is a table of 14 bytes a spell at 0x4bdd6e + 14 x spell, seven int16: 0,
    the spell points at Normal, Expert and Master (read at 0x422be5), the recovery at each
    (0x422bec). Spirit Arrow (45): 1, 1, 0 points and 90, 80, 80 points of delay. The
    spell points are those of `spells.txt` (columns A, X, M) but for Static Charge (13),
    which costs 2 at Expert where the text has 1. Every Dark spell is free in the minute
    after midnight, every day, and every Light spell in the minute after noon (0x422bfe looks
    at the hour, 0x908d20, being 0 or 12 and the minute, 0x908d24, being 0). The quick spell's
    key looks at the table's points without this rule (0x42b1cd), so with too few of them it
    attacks in that minute too; a click with Ctrl looks at no points (0x420b2d) and casts.
  - With too few spell points nothing is cast: "Not enough spell points" (`global.txt`
    586) for two seconds, no sound (0x422c37). A cursed member fails half the time (rand()
    % 100 < 50): "Spell failed" (428), sound 209, the points gone and 100 of recovery.
  - Hired people add 2, 3 or 4 to the skill (0x422b64), items half of it.
  - One missile at one creature (0x4230e1: spells 2, 4, 6, 11, 13, 18, 20, 24, 28, 32, 34,
    35, 37, 44, 45, 58, 65, 70, 82, 97, 99): the points are taken and the spell's object
    leaves from a third of the party's height towards the target. Acid Burst (30), Blades
    (39), Flying Fist (76) and Toxic Cloud (90) are the same from half of it (0x42322d).
  - Where that missile stops: Flame Arrow's (object 1010) as Spirit Arrow's, below; Fire
    Bolt's (1030), Incinerate's (1100) and each of Fire Blast's (1070) at 0x45d91b: it does
    its hit to the actor it stopped on (0x432240), which these spells do not roll for,
    becomes the object + 1, if the list has it (Incinerate's 1101 it does not: it is gone),
    and the spell's sound + 1 plays. The same case is that of Static Charge (2010),
    Lightning Bolt (2060), Implosion (2080), Cold Beam (3010), Ice Bolt (3050), Acid Burst
    (3070), Deadly Swarm (4030), Blades (4050, which must roll, below), Mass Distortion
    (4100), Mind Blast (6020), Psychic Shock (6090), Harm (7030) and Flying Fist (7090); the
    list has no 4051, 7031 or 7091. Magic Arrow's (4010) is Spirit Arrow's (0x45cd5d),
    Dragon Breath's (9080) the Fireball's (0x45d4dd).
  - Ice Blast's (3090, 0x45caa6) becomes the shard 3092 where it stops, on whatever it is, and
    hurts nobody itself. Seven copies of the shard leave from there, level, at 1000 units a
    second, their yaw the missile's + k x 256 (45 degrees) for k = 1 to 7, so none goes on
    the way it came; the missile is gone, with the spell's sound + 1. A shard falls, and
    where it stops (0x45cb71) it does the spell's hit to an actor, becomes 3091 and plays the
    sound + 1. The two shards 45 degrees off the way still have the actor the missile stopped
    on ahead of them, and hit it at once.
  - Destroy Undead's (8040, 0x45cf5c) does its hit only to an actor whose (number - 1) / 3 is
    24, 31 or 51 (the Ghosts 73-75, the Liches 94-96, the Skeletons 154-156), and no
    resistance lowers it (0x4318f3); it becomes 8041 and sounds on any other too.
  - Toxic Cloud's (9010, 0x45cffe) flies at 1000 units a second. A hit on the ground (type
    0), a decoration (5) or a face (6) is ignored: the case returns 1 and the mover goes
    on, which outdoors lets it through the ground and throws it back from a face, v + 2 x
    max(|v . n|, speed / 8) x n (0x4629b4, indoors 0x463491). A level floor (polygon type
    3) outdoors sets its upward speed to 0, so it slides (0x46296e); indoors it only puts
    it 1 unit above the floor (0x46344a), so it meets the floor again and again. On both
    it lies still once it goes less than 20 units a second over the floor, and then meets
    no actor any more (0x46315b). After each contact its speed is x 58500 / 65536. On an
    actor it does its hit, becomes 9011 and plays the sound + 1. At the end of its time
    (type 2, 0x45d01a), if it is then within 5020 units of its start, it becomes 9011 with
    sound 8 and hurts nobody; further off it is just gone.
  - Ring of Fire (7, 0x42398e): the actors within 512 units of the party at Normal, 1024 at
    Expert and Master (0x45c0d0: at most 99, not dying, dead or removed, by the quick
    measure 0x445420 from the party's feet to theirs, seen or not).
  - Inferno (10, 0x424142): outdoors nothing (`global.txt` 492); else the actors with a
    pixel in the picture that is no further than 4096 units (0x45be00, of the same states,
    looking at every second pixel of the pick buffer).
  - Both show the spell's object + 1 at each such actor, 0.8 of its height above its feet
    (the double -0.8 at 0x4b9408), and do it the spell's damage at once (0x430e50) with a
    push of 0. The party is not hurt. With nobody there the spell is cast all the same.
  - Fire Blast (8, 0x423b4f): 3, 5 or 7 missiles by mastery from a third of the party's
    height, at its pitch and its yaw + a, a from -170 to 170 in steps of 341 / (missiles -
    1), in 2048ths of a turn (341 is 60 degrees). The target is not read.
  - Sparks (15, 0x424467) and Shrapmetal (92, 0x429445), 3, 5 or 7, and Poison Spray (26,
    0x425063), 1, 3 or 5, make the same fan about the yaw and the pitch to the target; with
    none, the party's. Shrapmetal's leave from half of the party's height (0x4294e0). Poison
    Spray's (3030) and Shrapmetal's (9030; the list has no 9031) stop as Fire Bolt's do
    (0x45d91b), and so does Sun Ray's (8090).
  - Starburst (22, 0x424ab3) is Meteor Shower with its own object (2100) and line (495).
  - Rock Blast (41, 0x426405) leaves at the party's yaw and pitch, whoever is in view; Death
    Blossom (43, 0x426575) at its yaw and 256 up, 45 degrees (half of the quarter turn at
    0x55f614), however it looks. Death Blossom's (4090) bursts as a Fireball does on what it
    meets first, and is the one missile that the 5020 units do not stop (0x45c70f).
  - Sparks' missile (2030) has Toxic Cloud's case (0x45cffe). Rock Blast's (4070, 0x45cc3f)
    ignores the ground, a decoration and a face as well, but on an actor or at the end of its
    time (256 ticks) it bursts, with a reach of 512, the 5020 units allowing.
  - What falls and is not stopped rolls. Outdoors (0x4624d8), while it is less than 3 units
    above the ground, it is put 1 unit above it every frame; its upward speed becomes 0 on a
    level square, and on a steep one (normal z under 45000 / 65536) goes on falling; all its
    speed is x 58500 / 65536 every frame; and under 20 units a second along the ground it lies
    still, and then meets nobody. Indoors on the floor it is the same (0x462fbb-0x46306c). The
    object list's flag 0x80, which of the party's missiles only Sparks' has, makes it leap up
    from a level floor, of a model or indoors, at half the speed it came down with, if that is
    10 units a second or more (0x46293d, 0x462fe7); from the ground outdoors it does not.
  - Prismatic Light (84, 0x428c23) is Inferno the other way about: outdoors nothing (497);
    else the actors in view within 4096 units, at once. It looks for object 8060 + 1 to show
    at each; the list has neither (its "Prismatic Light" is 8070), so nothing is shown.
  - Sun Ray (87, 0x423323): indoors, or with the hour under 5 or 21 and over, it is refused
    with "Spell failed" (428); else one missile at the target. Death Blossom is refused
    indoors with the same line.
  - Moon Ray (96, 0x4297a1): indoors line 498; from 5 to 21 o'clock line 428. It rolls rand()
    % 4 + 1 for each point of skill once (0x42988f). Every actor in view within 4096 units
    shows object 9071 at 0.8 of its height and loses that many hit points (0x429938),
    whatever its resistance and Weak caster or not, with no line and no experience for a kill.
    Every member not Dead or Eradicated gets as many (0x47fb60): up to its full hit points,
    and Unconscious ends if it then has more than 0. (An effect is also drawn over the
    portraits, which the viewer has not got.)
  - Armageddon (98, 0x4299e1): indoors line 499; line 428 while one still shakes the ground
    (0x918938 not 0), or when the member has cast it 1, 2 or 3 times by mastery since the day
    last counted (the byte at member + 0x1619).
    - It sets 0x918938 to 256 ticks and 0x91893c to the skill, and throws 50 objects 4070
      straight up, each from a spot rand() % 4096 - 2048 from the party in x and y, 16 units
      above the ground (0x472040), at rand() % 500 + 500 units a second (0x429a89, 0x42aa10).
      They have no owner and no spell: they roll and burst as Rock Blast's, but hurt nobody and
      make no sound (sound 0 + 1 does not exist).
    - While it runs (0x4017d4) the party's yaw and pitch each change by rand() % 16 - 8 every
      frame, the pitch kept within 128 either way; every actor that can be hit gets rand() %
      100 - 50 added to its speed in x and y, rand() % 100 - 20 in z and rand() % 32 - 16 to
      its yaw, and is stunned (0x4619ae); and faces, ground and sprites are drawn with the
      palettes at 0x902780 (0x46b76e, 0x46b8fe): red alone, as bright as the colour's average
      (made at 0x47c793); the sky too, whose shade comes from the same routine as the ground's.
    - Then (0x40188c) each actor of the map that is not dying, dead or removed, and has neither
      of the timers at + 0x114 and + 0x124 running (0x4018a4, 0x4018bd: it is neither stone nor
      paralysed, "Creature states" below), loses 50 + skill less its resistance to
      Magic (0x421dc0), Weak caster or not, with no line. Below 0 hit
      points it dies with its experience; with exactly 0 it dies in the next frame without
      (0x401a31). Every member not Dead, Stoned or Eradicated takes the same as a blow of kind
      Magic (0x47fee0).
    - Entering a map sets 0x918938 to 0 (0x454abb).
  - The dword at member + 0x1618, whose second byte that is, counts the spells one may cast
    only some times a day (its first byte spell 88's, 0x42900b). It becomes 0 as a day counts
    at 3:00 (0x4883d8), at the end of a trip (0x4962d6) and when a year passes at once
    (0x43c5e8).
  - The damage (0x47f0a0), for each actor or missile: Flame Arrow rand() % 8 + 1 (0x47f0c3);
    for each point of skill Fire Bolt rand() % 4 + 1 (0x47f0df); Ring of Fire 6 + skill
    (0x47f131); Fire Blast 4 + rand() % 3 + 1 a point (0x47f13f); Inferno 12 + skill
    (0x47f173); Incinerate 15 + rand() % 15 + 1 a point (0x47f181).
  - The damage of the other schools' attack spells (0x47f0a0), whatever the skill: Static
    Charge 2-6 (0x47f1a7), Cold Beam two dice of 1-3 (0x47f21f), Magic Arrow 3-8 (0x47f2de);
    with one die for each point of skill: Lightning Bolt 1-8 (0x47f1ce), Implosion 10 + 1-10
    (0x47f1f9), Ice Bolt 1-7 (0x47f269), Acid Burst 9 + 0-8 (0x47f290: rand() % 9 with no 1
    added), Ice Blast 12 + 1-2 for each shard (0x47f2b4), Deadly Swarm 5 + 1-3 (0x47f2f7),
    Blades 1-5 (0x47f31d), Mind Blast 5 + 1-2 (0x47f3bb), Psychic Shock 12 + 1-12
    (0x47f3e5), Harm 8 + 1-2 (0x47f40b), Flying Fist 30 + 1-5 (0x47f435), Destroy Undead 16
    + 1-16 (0x47f45b), Toxic Cloud 25 + 1-10 (0x47f4b9), Dragon Breath 1-25 (0x47f52d), Poison
    Spray 2 + 1-2 for each missile (0x47f23f), Rock Blast 1-8 (0x47f344), Sun Ray 20 + 1-20
    (0x47f493), Shrapmetal 6 + 1-6 for each (0x47f4df); with no die Sparks 2 + skill (0x47f1c0),
    Starburst and Death Blossom 20 + skill (0x47f36f), Prismatic Light 25 + skill (0x47f485); and
    Mass Distortion 25 + 2 x skill hundredths of the hit points the actor has left
    (0x47f37d).
  - A spell that is refused where the party is, or at that hour, says its line for two
    seconds with sound 209 (0x4297cc), and takes no points and no recovery.
  - At the end (0x425ce9) the member recovers for the table's points of delay x 2.1333
    ticks; Speed does not shorten it, as it does an attack's. Then the spell's sound.
- Spells, read from `MM6.exe`: the missile of Spirit Arrow, object 5000: 4000 units a
  second, 768 ticks, straight (flags 372), with a violet light. Object 5001 does not
  exist, so it has no explosion. Its case (0x45cd5d) is also the arrow's (500) and Flame Arrow's (1010):
  where it stops, on an actor, a wall or the ground, it does its hit (0x432240), is gone,
  and the spell's sound + 1 plays, hit or miss.
  - The spells 2, 35, 39 and 45 must roll to hit (0x431867), as an arrow does and with 5
    for each point of skill on top: rand() % (AC + 2 x attack + 30) + 5 x skill >= AC +
    15 (0x421cb0). The attack is the member's for a shot (0x47e810), with a bow or without.
  - The distance does not count. The object's byte + 0x54, which the roll reads as the
    range class, is for the party's missiles the low byte of the distance in units
    (0x4046f0 returns the distance at + 0xc; copied at 0x4231ce for a spell and at
    0x422d92 for an arrow); only creatures' missiles get 1, 2 or 3 there by the distance
    (0x4050aa and on). So a shot from any distance rolls as from near, but for the three
    distances in 256 whose low byte is 0 (the attack is then the blow's), 2 or 3 (1.5 or 2
    times as hard); the viewer leaves those three out for spells.
  - A miss does nothing: no line, and the actor does not turn hostile. A hit does the
    spell's damage (0x47f0a0; Spirit Arrow rand() % 6 + 1 whatever the skill, 0x47f3a4),
    halved if the caster is weak, less the actor's resistance to the spell's kind (Magic),
    with line 134; the actor is pushed as by an explosion (0x431989), but along the
    missile's flight.
- Active spells, read from `MM6.exe`: the spells that last until a time on the clock.
  - One is 16 bytes: the time it ends (int64, 0 for none), its power (int16), its caster's
    mastery (int16, 1-3), an overlay (int16), and a byte each for the caster and flags. The party
    has 16 from 0x908e34: 0 Protection from Fire, 1 Cold, 2 Electricity, 3 Magic, 4 Poison, 5
    Feather Fall, 6 Water Walk, 7 Fly, 8 Guardian Angel, 10 Wizard Eye, 11 Torch Light. A
    member has 16 from + 0x1268: 0 Bless, 1 Heroism, 2 Haste, 3 Shield, 4 Stone Skin, and what
    raises 5 Luck, 6 Intellect, 7 Personality, 8 Accuracy, 9 Speed, 10 Might, 11 Endurance.
  - A cast (0x44a970) takes a place that is free or whose spell ends no later than the new
    one, whatever their powers; a spell that would end sooner than the one there changes
    nothing. 0x44aa60 ends one.
  - What each adds (0x483800, by the number of the stat): its power, to the stat it is named
    for, Stone Skin to armour class, Bless to a blow's and a shot's attack, Heroism to a
    blow's damage, the party's protections to every member's resistance. Haste takes 25 off
    the recovery of a blow and a shot (0x481e26). Shield halves the damage of a creature's
    arrow (object 500) and laser bolt (590) that hit the member, before its resistance
    (0x431f3e).
  - The nineteen of them the viewer has so far; s is the skill, and three values are
    Normal, Expert and Master:

    | Spell | Case | Power | Lasts | For |
    | --- | --- | --- | --- | --- |
    | Protection from Fire (3), Electricity (14), Cold (25), Magic (36), Poison (69) | 0x4236e3, 0x42439d, 0x424f99, 0x426087, 0x427ebb | s, 2s, 3s | s hours | the party |
    | Haste (5) | 0x42379f | 0 | 64 + s minutes, at Master 64 + 3s | one member, everyone from Expert |
    | Shield (17), Stone Skin (38), Bless (46), Heroism (51) | 0x42472a, 0x426151, 0x4266e4, 0x426c21 | s + 5, Shield 0 | 64 + 5s minutes, at Master 64 + 15s | one member, everyone from Expert |
    | Lucky Day (48), Precision (59), Speed (73) | 0x42698d, 0x4275cd, 0x428114 | 2s + 10, 3s + 10, 3s + 10 | s hours | one member, everyone at Master |
    | Meditation (56): Intellect and Personality; Power (75): Might and Endurance | 0x427359, 0x4283b8 | the same | s hours | one member, everyone at Master |
    | Guardian Angel (50) | 0x426b97 | 0 | s hours | the party |
    | Day of the Gods (83): all seven stats | 0x428a43 | 2s + 10, 3s + 10, 4s + 10 | 2s, 3s, 4s hours | everyone |
    | Hour of Power (85): Bless, Heroism, Stone Skin, Shield and Haste | 0x428da4 | s + 5, Shield and Haste 0 | 64 + 5fs minutes, Haste 64 + fs, with f 2, 3, 12 | everyone |
    | Day of Protection (94): the five protections, Feather Fall and Wizard Eye | 0x4295fe | 2s, 3s, 4s | s + 4 hours | the party |

    A Weak member gets no Haste, from either spell; the cast costs the same.
  - A spell for one member asks for it (0x422000; the bytes at 0x42244c, by spell - 5, say
    from which mastery each does not): window 0x1b with four round buttons, radius 35, at the
    faces' (52, 165, 280, 390; 422) with the keys 1-4 (message 0x45), and "Select Target"
    (`global.txt` 39) in the status bar for two seconds. The world and its clock stand still
    (0x4194b1 calls 0x420db0), so the keys for walking, attacking and casting do nothing
    (0x42adbe). Esc closes it with nothing spent (0x42be55); another cast or an attack does too
    (0x422124, 0x429efe). When a member is chosen (0x42c3a7) the caster gets a recovery of 300
    ticks, which 0x482c80 lets stand when the cast's own is shorter, as it is for all ten of
    these; then the cast goes on, and only now are the spell points looked at: with too few
    nothing is cast, but the 300 ticks stay.
  - What ends them: their time, looked at once a frame as the clock runs (0x488973-0x488a1f,
    0x44ab00), after which a member whose Haste ran out is Weak from that moment, also one
    that was already (0x4889c4); a rest and every trip (0x484d40, "Resting and waiting"),
    without the weakness; and the party's fall. 0x484520, the end of the bonuses, leaves them.
    Hit points and spell points above the full ones stay as they are when a spell ends.
  - The party's fall (0x453d82-0x453e8c) looks for a Guardian Angel first. With one half of the
    gold stays, and the members wake with 1 hit point if a Normal caster cast it, half of
    their full ones for an Expert, all for a Master, worked out once every active spell and
    condition is gone.
  - What shows them are overlays (`DOVERLAY.BIN`: a number, a type and an animation of
    `DSFT.BIN`; at most 50 at a time from 0x5e2190). 0x4918e0 draws a picture of w pixels
    from x - w / 2 + 1 on with its lowest row on y; overlays of type 0 and 2 (0x4361a0,
    0x436010) are moved down by half their height, so their middle is on their place.
    - A cast shows one on the faces of those it is for (0x4358f0, places 100-103), their middles
      at x 51, 163, 276 and 388, y 422: the overlay with the number of the spell's object
      (3 has 1020, 85 has 8070), but Guardian Angel none. Day of Protection asks for 9050,
      which the table does not have, and so gets its first entry, 1020. There are three
      animations of six pictures, 16 ticks each: yellow, green-white and red-white stars.
    - While it lasts each member's Bless is at x 19, 132, 245, 357, y 456 (10000), Heroism at
      31, 144, 257, 369, y 468 (10001), Haste at 50, 163, 276, 388, y 472 (10002), Shield at
      69, 182, 295, 407, y 468 (10003), Stone Skin at 82, 195, 308, 420, y 469 (10004). The
      party's Guardian Angel is at (23, 24) (10007), its Water Walk at (40, 326) (10005,
      0x42543d) and its Fly at (447, 17) (10008, 0x424a57): over the world.
    - 0x4354e0 draws the party's on the frame's panel, their lowest row on y 254: Feather Fall
      at x 500 (10013), Fire 521 (10009), Electricity 543 (10010), Cold 567 (10011), Poison 588
      (10012), Magic 610 (10014); and Wizard Eye's at (556, 30) (10015).
  - The right button, held (0x4113c0; the clock stands still meanwhile), opens a box at (38,
    60), 400 wide, in arrus.fnt: below y 351 member x / 118's, and at x 489-625, y 230-255 the
    party's. Both only while no other screen is up (0x4bcdd8 is 0; a house is 13) and 0x5f811c
    is negative (not traced).
    - The member's (0x41a560) is 162 high and 19 more for each spell. The face is at (24, 24)
      in `facemask` at (22, 22). From (120, 22), 16 apart: "%s the %s" (`global.txt` 429) in
      RGB(255, 255, 155); hit points (108) and spell points (212), "now / full", now in green
      (0, 255, 0) over the full ones, white at them, red (255, 0, 0) at a quarter or less, else
      (255, 255, 100); the condition (47), Good in white, one that is Asleep, Paralyzed,
      Unconscious or has a medium poison or disease (225, 205, 35), one Dead, Stoned,
      Eradicated or with a severe one (255, 35, 0), others (0, 255, 0); the quick spell's short
      name (172), or "None" (153). At (14, 114) "Active Spells: %s" (450), with "None" if there
      are none. From y 134 the spells, names at x 52: Heroism (440), Haste (441), Stoneskin
      (442), Bless (443), Shield (279), Lucky Day (445), Meditation (296: Intellect or
      Personality), Precision (447), Speed (211), Power (449: Might or Endurance), the first five
      with their icon at x 32, its lowest row 13 below the line's top.
    - The party's (0x41b4a0) is 63 high and 28 more for each: "Active Party Spells" (451)
      centred at y 12, then "None" centred at y 40, or from there each in its colour: Torch Light (452) (255,
      85, 0), Fly (455) (150, 212, 255), Water Walk (456) (0, 128, 255), Guardian (457) (255,
      255, 128), Wizard Eye (453) and Feather Fall (454) as Fly, Prot Fire (458) as Torch Light,
      Prot Elec (459) as Fly, Prot Cold (460) as Water Walk, Prot Poison (461) (255, 128, 128),
      Prot Magic (462) (150, 100, 80). From Wizard Eye on they have `ibground` at x 17, 11 above
      the line's top, and on it their icon at x 32, its lowest row 14 below it.
    - The time that is left (0x41a2f0) ends 20 from the box's edge: days (56, 57) if there are
      any; hours (109, 110) if any; minutes (437, 436) if any and no days; seconds (439, 438) if
      any and no hours, also after days.
- Creature states, read from `MM6.exe`: what a spell can leave a creature in for a while.
  - An actor has nine timers from + 0xC4, 16 bytes each, laid out as an active spell: 1
    Charmed (0xD4), 2 Cursed (0xE4), 3 Shrunk (0xF4), 4 Afraid (0x104), 5 Stone (0x114), 6
    Paralysed (0x124), 7 Slow (0x134), 8 Feebleminded (0x144); what 0 is is not known. They
    begin by 0x44a970, as an active spell does, so one that would end sooner than the one
    there changes nothing; 0x44aa60 ends one; and the creatures' loop lets them run out
    (0x401a85, 0x401ceb by 0x44ab00).
  - Whether a spell takes hold of an actor (0x421e90): never with a resistance to Magic of 200
    or more; else if rand() % (resistance + level + 30) < 30. The skill does not count.
  - The spells; s is the skill, a minute is the clock's, and three values are Normal, Expert and
    Master:

    | Spell | Case | Object | What it does | Lasts |
    | --- | --- | --- | --- | --- |
    | Turn to Stone (42) | 0x423492 | 4080 | Stone | 5s, 10s, 20s minutes |
    | Charm (61) | 0x423492 | 6050 | Charmed | 3s, 6s, 12s minutes |
    | Feeblemind (63) | 0x423492 | 6070 | Feebleminded | 5s minutes |
    | Slow (81) | 0x423492 | 8030 | Slow | 3s minutes |
    | Paralyze (86) | 0x423492 | 8080 | Paralysed | 3s minutes |
    | Shrinking Ray (93) | 0x423492 | 9040 | Shrunk 2, 3 or 4 times | 5s minutes |
    | Finger of Death (95) | 0x423492 | 9060 | kills, in 3s, 4s, 5s of a hundred casts | |
    | Stun (34) | 0x4230e1 | 4000 | delays the next attack, and pushes | |
    | Dark Containment (99) | 0x4230e1 | 9100 | bursts, and any of the eight states | half a minute to 15 minutes |
    | Turn Undead (52) | 0x426e16 | 5070 | the undead in view Afraid | 3s minutes and 3 seconds |
    | Mass Fear (62) | 0x427819 | 6060 | all others in view Afraid | 3s minutes |
    | Mass Curse (91) | 0x42928b | 9020 | those in view Cursed | 2s, 3s, 4s minutes |
    | Dispel Magic (80) | 0x4287fd | 8020 | ends all states of those in view | |

  - The missiles of 0x423492 start at a third of the party's height. Where one stops
    (0x45d747) that is not on an actor, or on one that its spell does not take hold of, it is
    gone without a sign. Else the timer begins, it becomes its object + 1 and the spell's
    sound + 1 plays; Turn to Stone and Paralyze also set the actor's state to 0, standing, as
    Dark Containment does for these two (0x45d1c3, 0x45d227). No damage is done, and nobody turns hostile.
  - Finger of Death (0x45d60d): on an actor, if rand() % 100 is below the chance, which the
    missile carries, and then the spell takes hold, the actor dies at once (0x403050), a stone
    one too, for no experience and with no line. The explosion always shows, without a sound.
  - Stun stops as any missile for one creature (0x45d91b), its explosion and its sound on
    anything. Its damage is 0. If it takes hold, the actor's recovery grows by (2s + 10, 4s + 10,
    4s + 10) x 2.1333 ticks and it is pushed along the flight as hard as a spell can (10 x 50
    units a second).
  - Dark Containment (0x45d0fc): if it stops on an actor, eight times in this order, for Shrunk,
    Stone, Paralysed, Cursed, Slow, Charmed, Afraid and Feebleminded, it rolls rand() % 30 + 1
    seconds of real time (128 ticks each, half a minute of the clock), a mastery of rand() % 3
    + 1 (the power, which only Shrunk uses, is one more) and whether it takes hold. Then,
    wherever it stopped, it bursts as a Fireball for 50 + s (0x47f55e). Those it turned to
    stone or paralysed the burst spares; those it charmed or frightened it wakes.
  - Turn Undead takes the actors in view within 4096 units whose (number - 1) / 3 is 24, 31 or
    51, whatever their resistance. Mass Fear leaves those out, shows its explosion on every
    other and then looks whether it takes hold. Mass Curse shows one only on those it takes
    hold of. All at 0.8 of the actor's height.
  - Dispel Magic first takes s off the caster's recovery, which does not go below 0. On every actor
    in view within 4096 units its explosion shows, twice in the same place, and its push ends;
    if it takes hold, all nine timers end. It takes nothing from the party. A charmed actor
    whose charm ends so keeps its hostility of 0 until something hits it.
  - Held is one that is stone or paralysed. "Can be hit" (0x409170) is false for it, and so:
    - the creatures' loop passes it over (0x401d7e): it does nothing, and its recovery and the
      time of its action stand still;
    - it is not the target when aimed at (0x42273e, 0x42a010), a click on it does nothing
      (0x420bd6), a burst (0x430cd9) and Armageddon (0x4018a4, 0x4619b8) spare it, its kind
      turning hostile passes it over (0x4325c4), and it does not count for an encounter
      (0x454c3d);
    - but it is among those in view, round the party and nearest, missiles meet it (0x45ee00),
      and it keeps the party from resting (0x42a680);
    - one that flies loses the flag for it while it is held (0x46162b), and falls;
    - when the creatures go back (0x408f80) it stays as it is, but for its hostility.
  - Stone also takes away all damage of a blow, an arrow (0x430f36) and a spell (0x431915), but
    Moon Ray's (0x429938). Damage of 0, from stone or a resistance, neither angers the actor nor
    makes it stagger, and no line says it (0x431303, 0x431935).
  - Charmed: its hostility is 0. When its time is up it is its kind's again.
  - Afraid: when its action is over, before anything else (0x402078), an actor within 10240
    units runs from the party by the routine of one low on hit points (0x402dd0); further off it
    walks about. That routine lets one with the party within 307.2 units of its rim not run: it
    fidgets, or stands facing the party for 256 + rand() % 256 ticks, one time in two each.
  - A hit (0x403730) ends Charmed and Afraid, and death Stone and Paralysed (0x403050).
  - Cursed: rand() % 100 < 50 fails a blow, an arrow or a laser bolt before its roll to hit
    (0x431c3e, 0x431f0a).
  - Shrunk: what its blows and missiles do is divided by the power, after Shield and before the
    member's resistance (0x431d6c, 0x431ff0). Its sounds play at 0x8133, 0xAC44 or 0xD755
    instead of 22050 (0x4036a7), and it is drawn divided by the power (0x433d66, 0x46b576). Its
    height, for what hits it, stays.
  - Slow: it goes at half its speed, before the doubling of one that pursues or flees (0x46090d,
    0x4616ef), and its recovery after an attack is doubled (0x403f19, 0x404109, 0x404312,
    0x404522).
  - Feebleminded: it does not cast its spell, but goes round the party instead (0x4041f0).
  - One that is held shows the first picture of its animation (0x433be6, outdoors 0x46b402). A
    stone one is drawn with a palette of its own (0x8fc380; 0x434886, 0x46b6fc), made at
    0x47c5ef: a colour's saturation x 0.7034, its value (v - 0.8) x 0.8387 + 0.8, and then the
    average of its red, green and blue for all three.
- Reanimate (89, object 9000, sound 18000), read from `MM6.exe` (0x429104). The spell points go first
  (0x421f30).
  - It is for the nearest actor within 4096 units, of those with a pixel in the picture drawn, whose
    state is 5, dead (0x45bf20 with 1): not for one that is still dying (4), and wherever the
    crosshair is. Without one, line 496 of `global.txt` for two seconds and sound 209 (0x4297cc),
    and no recovery.
  - Its explosion 9001 shows at 0.8 of the actor's height. If the actor's full hit points are more
    than 10, 20 or 30 for each point of skill, by the mastery, that is all, without the spell's
    sound; the recovery is taken all the same.
  - Else the actor rises (0x4034f0): state 16 with the animation of dying, which is drawn backwards
    (0x4441a0) for as long as it takes, its full hit points, and the sound of its dying, higher
    for one that is shrunk. Then it goes on as any other. Its timers stay. What gives it another
    state before that, such as a hit (0x403730) or Armageddon's shaking (0x4619ae), ends its rise.
  - Its hostility is set to its kind's (0x429262), and what its treasure is rolled from to 0
    (0x42926f to 0x429282). The item it carries (0xA4) stays, so its body gives that and no gold. One
    whose Charm still runs is peaceful until that ends (0x401d52).
- Read from `MM6.exe`, the creature's box (what a right click on a creature shows; MM6
  has no Identify Monster skill, so everyone sees the same):
  - While the right button is held in the 3D view the thing under the pointer is read
    from the pick buffer (0x41161b); a creature opens a box 256x256 at y 40, x = pointer
    + 30 if the pointer is at 320 or left of it, else pointer - 286 (0x411620), kept on
    the screen (0x40fae0).
  - The box (0x40f710): `parchment` tiled from its corner, `cornr_ul`, `cornr_ll`,
    `cornr_ur`, `cornr_lr` at its corners (32x32), then `edge_top` and `edge_btm` (10
    high) from x 32 cut to w - 64, and `edge_lf` and `edge_rt` (10 wide) from y 32 cut
    to h - 64; slots loaded at 0x418227.
  - Its contents (0x41ce20): the creature's pictures from the front at their own size,
    middle on the box's, top at 50 + the kind's offset (int8 table 0x4bd10c, by
    (number in monsters.txt - 1) / 3: -40 archers, -120 gargoyles, +30 spiders), cut off
    12 pixels inside the box (14 on the right and below). First shown it fidgets for 128
    + rand % 256 ticks; then it stands 128 + rand % 128 ticks and attacks (30 in 100) or
    fidgets once, in turn. The name centred at y 12 in comic.fnt, RGB(255, 255, 155); a
    creature that is an NPC is "%s the %s" (global.txt 429).
  - The health bar (0x417ab0): W = full hit points within 25..200; `mhp_bg` cut to W at
    ((256 - W) / 2, 32) with `mhp_capl` left of it and `mhp_capr` right of it; over it at
    y 34 `mhp_grn`, `mhp_yel` or `mhp_red` cut to W x hit points / full: red at 0.34 of
    them or less, yellow at 0.67 or less (doubles at 0x4b9390, 0x4b9388).
  - Then, in smallnum.fnt, the spells on it ("Creature states" above), in the order of their
    timers (0x41d1cf): Charmed (global.txt 591), Cursed (52), Shrunk (592), Afraid (4), Stoned
    (220), Paralyzed (162), Slowed (593), Feebleminded (594), at x 12 from the bottom up, the
    first of them three lines and 12 above the box's lower edge; and only if a member carries item
    435 (Horn of Ros) "Hit Points: N" (global.txt 108) centred at the bottom. Nothing
    else: no level, armour class, resistances or attacks.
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

The screen inside a building (read from `MM6.exe`; positions on the 640x480 screen)
- `EnterHouse` is at 0x43c300. A building's record (0x30 bytes at 0x52d530 + number *
  0x30) is filled from `2DEvents.txt`; its column 4, the picture number, picks one of
  119 records of 16 bytes at 0x4be888: the name of the room's video (`Anims1.vid`,
  `Anims2.vid`), the number of the board `evpanNNN`, the keeper's portrait `npcNNN`
  (0: nobody keeps the place), the kind of building as a byte, and a voice number.
  Record 0 has no video and board 4.
- The window is drawn at 0x497e00: the small map's arch `tap` at (468, 0), the board
  (152 x 353, nothing see-through) at (481, 0), the building's name in `create.fnt`,
  white, centred between x 490 and 622 at y 2. Lines of a font are its height less 3
  apart. `border5` (7, 8) and `border6` (461, 8) round off the opening's upper corners
  over the video, black see-through. The video plays at (8, 8), goes round, and starts
  again after every click (0x4a63e0 opens it, 0x4a60a0 draws a frame, 0x4a68b0 rewinds).
- Who is there (0x43c140): the keeper if the room has a portrait, then everybody whose
  building in `NPCdata.txt` this is and who is not with the party, then, where the
  building's "other exit" columns name one, a picture of the way on (table at 0x4beff8:
  1 `castle`, 2 `dungeon`, 3 `idoor`, 4 `isecdoor`, 5 `istairdn`, 6 `istairup`, 7 `itrap`,
  8 `outside`).
  Portraits are 63 x 73. Where they hang depends on how many there are (table at
  0x4be7e0): one at (525, 34); two add (525, 129); three add (525, 224); four at
  (525, 34), (486, 129), (564, 129), (525, 224); five at (525, 34), (486, 129),
  (564, 129), (486, 224), (564, 224); six in two columns x 486 and 564 at y 34, 129, 224.
  With fewer than four, each has a line under it in `create.fnt`, RGB (21, 153, 233),
  centred between x 483 and 630 at y 108 + 94 * its place: the keeper's title, a
  person's name, the name of the map a way leads to. One person alone is turned to at
  once. A click on a portrait sends message 0x19a (0x4998a0).
- Talking to someone (0x497240): only that portrait, at (525, 34); under it "%s the %s"
  (`global.txt` 429) with name and profession. The topics are a list in `arrus.fnt`,
  centred in the 148 pixels from x 483, white, the one under the mouse RGB (225, 205,
  35); each is clicked in a box from x 480, 140 wide. Vertically (0x497705), with H the
  height of all lines of text and n topics: the step is s = min((174 - H) / n, 32); the
  first topic stands at (174 - n * s - H) / 2 - s / 2 + 138 + s, each next one s below
  the end of the one before, less a pixel. A shop's keeper has the list from 0x498490:
  Buy (33), Sell (200), Identify (113), Repair (179), Special (210) for weapons,
  armour and magic, Buy and Sell for the general store (which starts at 130, not 138).
- What is said goes on a strip at the bottom of the opening: the text in `arrus.fnt`,
  wrapped between x 13 and 458; the strip is the text's height + 7 tall (h), and if
  that would not fit in the opening the text is set in `create.fnt` instead. The top
  h rows of `leather` go at (8, 352 - h), `endcap` (460 x 5) above them at (8, 347 - h),
  the text from (13, 354 - h).
- The Exit picture `buttesc1` (61 x 28) hangs at (526, 313) and is clicked in a box of
  75 x 33 from there; pressed it is `buttesc2`. It and Escape go back from a person to
  the room, or out (0x4a4aa0). The status bar says "Exit Building" (80) or "End
  Conversation" (74), and over a portrait "Converse with %s" (435) or "Enter %s" (411).
- Sounds: entering 6; then, if the room's voice number is not 0, the greeting
  30000 + 100 * voice + 1 (0x496520). Leaving (0x496310, then 7): weapon, armour and
  general stores say 30003 + 100 * voice to a party with more than 10000 gold (and
  other lines to one that bought or sold), a temple (kind 23) always says it. Clicks on
  portraits and topics are silent; Exit plays 75.
- Kinds of building, the byte in the room record: 1-4 weapon, armour, magic and general
  store, 5-16 the guilds, 17 thieves, 18 mercenaries, 19 town hall, 20 throne room,
  21 tavern, 22 bank, 23 temple, 24 castle entrance, 25 dungeon entrance, 26 the seer,
  27 stables, 28 boat, 29 private house, 30 training, 31 jail, 32 circus.
- A doorway to another map: `MoveToMap` with a building number (byte 0x1d of the
  instruction) or a picture number (0x1e) that is not 0 opens the transition screen
  instead of moving (opened at 0x43a070, drawn at 0x43a300). It has the same board, the
  picture of the way (table at 0x4beff8) at (525, 34), `buttyes1` at (486, 313) and
  `buttesc1` at (566, 313). With a building it plays the room's video and greeting, has
  the destination's name from `MapStats.txt` at the top (centred between x 493 and
  619) and, centred in the box 148 x 212 from (483, 101) in `create.fnt`, the row of
  `trans.csv` with the building's number; the status bar says "Enter %s" (411). With no
  building there is no video: the world stays in the opening, the name is the map one
  is in, the text "Do you wish to leave %s?" (409), the status bar "Leave %s" (410). A
  castle's gate is such an instruction with no map and no place; the script goes on
  with its next line, an `EnterHouse` for the throne room.
- The way on from inside a building: the columns Pic, Map and Questbit of `2DEvents.txt` are three
  int16 at + 0x28, + 0x2a and + 0x2c of the building's record (0x52d558, 0x52d55a and 0x52d55c +
  0x30 x number). While the last is above 0 and that quest bit is not set, the board leaves the way
  out (0x43c17d), as if the building had none: who is then alone there is turned to at once. Two
  buildings have such a bit. The High Council (165) has 167 for the way to the Oracle: each script
  that rewards one of the council quests with an award sets it when it finds the other six awards
  there, whichever comes last (`Global.evt` 11, 33, 52, 62, 80, 89 and 380). The Oracle's room (170)
  has 169 for the way to the Control Center, which she sets herself (event 77).
- The game makes the board's list when the building opens (0x43c6a0; the one other caller, 0x496947,
  is not traced). After a scene it opens the High Council again (0x4a68e0 to 0x4a6926), and no other
  building. The viewer works the list out anew all the time. So when the Oracle sets bit 169, the way to
  the Control Center hangs beside her at once, and in the game only at the next visit.
- The board has room for six pictures (the table at 0x4be7e0), and the way comes last. The six
  councillors would leave it none, but Slicker Silvertongue is gone before bit 167 can be set.
- The way on (0x42f036) leads to the start of its map, unless the Questbit column is below 0. Such a
  number is no bit, and the board always shows the way. Without the sign, 1 to 6, it picks a
  place from the tables of x, y, z and yaw at 0x4be3b8, 0x4be3d0, 0x4be3e8 and 0x4be400 (six dwords
  each). Six houses in Free Haven have -1 to -6: each leads down its own ladder into the sewer. The
  viewer puts the party at the map's start marker, by whichever house it goes in. The marker is at the
  ladder of place 5, but not on the same spot, and the party faces another way there.
- Not traced: the click boxes of the transition screen's two buttons (taken to be 75 x
  33 like the Exit button's; Y and N as keys are the viewer's), what the keepers of
  temples, taverns, banks, guilds, town halls and training grounds offer,
  and the colours `FONTPAL` gives the fonts (the letters are taken as white
  with a black shadow).

Opening hours (read from `MM6.exe`)
- They are the columns Open and Closed of `2DEvents.txt`, two int16 at + 0x24 and + 0x26 of a
  building's record (0x52d554 and 0x52d556 + 0x30 x number). Only 0x43c300 reads them, the
  routine that opens a building, before anything of its screen (0x43c41b). Every script that
  leads into a building goes through it (`EnterHouse`, 0x43e09d), the doors of coaches and
  ships too. The transition screen of a `MoveToMap` (0x43a070) does not ask.
- With last = Closed - 1: where last is after Open, the building lets the party in while Open
  <= hour <= last. Any other one lets it in while hour >= Open or hour <= last: those open over
  midnight, and those without hours, whose two cells are empty and read as 0, always.
- The hours in the file: shops of weapons and armour, training grounds and the guilds of the
  schools but Light and Dark 6 to 18; magic shops 8 to 16; general stores 5 to 22; stables and
  ships 5 to 18; banks 9 to 17; town halls 10 to 14; taverns 5 to 2; temples 5 to 1; the
  mercenaries' guilds 9 to 21, the thieves' 18 to 6, Light 10 to 14, Dark 22 to 2. Houses, throne
  rooms, dungeons, the circus and the rest have none.
- Shut, the screen does not open, there is no sound, and no time passes. The status bar shows
  `global.txt` 414, "This place is open from %d%s to %d%s", for two seconds (0x43c4ec), cut to 450
  pixels. An hour above 12 is written less 12 with line 473 ("pm"), any other as it is with 472
  ("am"), so noon would be "12am"; no building has it. The selected member says speech 3
  (0x43c546). The routine returns 0, and the script goes on with its next line (0x43e0a4).
- Once in, the party is not shown out at closing time: the clock stands inside.

Timers (read from `MM6.exe`)
- A map's script asks for them with two ops: 0x1f (`OnTimer`) and 0x26 (`OnRefillTimer`), each
  with yearly, monthly, weekly, hour, minute and second, a byte each, and an interval, a uint16
  in half game minutes (128 ticks, a second in the room). As a map loads (0x456a41), 0x439940
  goes through every line of its scripts and makes a timer of each of these two, wherever in the
  script it stands: a well's refill timer comes after what a drink does. When a timer fires, the
  script runs from that line on (0x43c7c0, the line in 0x54d03c); `Global.evt` has none.
- With an interval, a timer counts that many half minutes, fires once they have gone by, and
  counts from the start again. The other fields are not looked at.
- Without one it has a time it is due (0x439bd3-0x439db0): yearly, monthly or weekly, the first of
  them that is not 0, the clock at loading and 336, 28 or 7 days; else the day after loading at
  its hour, minute and second, never the same day. An hour above 23 falls days later: the Temple
  of the Sun has 88, 208 and 244.
- An `OnRefillTimer` without an interval is due at once, its time being 0, when the party has never
  left the map before, or left it a whole day ago or more, whatever its fields say
  (0x439af4-0x439bc7). The time of leaving is in the map's saved state (0x5f7d74 indoors, 0x689c78
  outdoors), written as the map is saved on leaving it (0x44f46e, 0x44f487).
- The timers are looked at once a frame (0x43e890, before the clock's routine), but only when half
  a game minute or more, rounded down to whole ones, has gone since the last look (0x54f048). An
  interval timer takes all of that off its count, and fires at most once for it. A timer that is
  due fires, and its time moves on by 336, 28, 7 or 1 days (0x43e956). If that is past too, it
  fires again at the next look, a second later: so a refill timer that was due at once goes on
  firing until its time has caught up with the clock.
- They stand still with the clock (0x4d5184): in a building, on a book's page, in the menu and on
  the Rest screen. The first look after a rest or a wait sees all of its time.
- The last look is kept from map to map: the first one after a trip sees the days of the trip. It
  is not set again by New Game either. It starts as 0, and a clock set back reads as a very long
  time (the difference is compared without its sign, 0x43e915). So the first look of a new game
  fires every timer with an interval.
- What a timer's script does shows as if the party had started it: `StatusText` (0x43d855) puts
  its line in the status bar for two seconds, over the one that is there.

Refills (read from `MM6.exe`)
- Loading a map passes today's day number (the days since the game began, plus 1) and the map's
  Refill Days (`MapStats.txt`, "Refil Days"; + 0x1c of the map's record) to 0x48a9e0 indoors
  (called at 0x4553cf) and 0x47bae0 outdoors (called at 0x469e4c).
- The map's saved state begins with how often it has refilled and the day number of the last time
  (0x5f7aa8 + 0x2c4 and + 0x2c8 indoors, + 0x604c8 and + 0x604cc of the map's record outdoors). The
  map refills when today less that day is at least its Refill Days, or when that day is 0: the
  party has never been there (0x48beb1-0x48beda, 0x46dac1-0x46dac9). So a first visit is a refill
  too, the days are counted from the last refill, and a visit in between does not put it off.
  They are days of the calendar: a map that is due on a day is due from its midnight on.
- A refill takes the map's whole state from the game's own file again (`.dlv`, `.ddm`): creatures,
  loose objects, chests, doors, the 200 bytes of map variables and the 56 of time. Of the old
  state only what the party has seen of the map stays (875 bytes indoors, two blocks of 968
  outdoors, 0x46dc47), and the count and the day are written anew.
- The time of leaving is in those 56 bytes, and all 67 of the game's files have 0 there. So a map
  that has refilled was never left: its refill timers are due at once ("Timers"), and its sky is
  the first one ("The sky over an outdoor map").
- Then the spawn points are filled, with creatures (0x455910) or with items (0x455ed0), indoors at
  0x455471-0x4554b1 and outdoors at 0x469e7e-0x469ebe. And up to 125 decorations without an
  event, of the kinds 0x76 to 0xb6 that 0x455220 picks out, each get a number rolled for their
  kind (0x455050, kept in the bytes from 0x5b2347 on; what it starts is not traced).
- Refilled or not, the creatures go back to where they started as the map is loaded (0x455447,
  0x469e5b, "Creatures go back" under "Resting and waiting"), unless bit 0x2000 of 0x6107d8 is
  set, and some loose objects go (0x409110, "Things on the ground").

What a body gives (read from `MM6.exe`)
- A creature that a map file places can carry one fixed item: the `u16` at 0xA4 of its record, the
  number of the item in `items.txt`, 0 for none. Thirteen creatures of the game's maps have one:

  | Map | Creature | Item |
  |---|---|---|
  | `cd2` | Lich King | 159 |
  | `d02` | Queen Spider | 481, the Spider Queen's Heart |
  | `d04` | Fallen Defender | 559 |
  | `d05` | Snergle | 498, Snergle's Axe |
  | `d12` | Warlock | 448 |
  | `d14` | Ethric | 464 |
  | `d17` | Werewolf Leader | 458 |
  | `pyramid` | Sentinel of Varn | 575 |
  | `t7` | two Priests of Baa | 567 and 492, two keys |
  | `t8` | Q | 435 |
  | `zddb01` | Longfang Witherhide | 455, the Dragon Claw |
  | `zdwj02` | Devil of Baa | 506, the Devil Plans |

- A creature made later, from a spawn point or by a script, carries nothing: its record is cleared
  first (0x44c10c in 0x44c060).
- The search (0x421670) comes from a click (0x420b20) and from Space (0x45bc55), and only for a
  creature in state 5, dead (0x420afc, 0x45bc45). The click must be less than 512 away
  (0x420b0e). A click on a creature that is still dying is like one on a living creature: when it
  is hostile (0x3E is not 0) the party attacks (0x420b93). The attack leaves out the dying
  (0x42a015) and is for the nearest other creature in view (0x42a430). Space passes over a
  dying one (0x45bb2d).
- The search gives, in this order:
  1. The gold: as many dice as 0x37 of the record says, with as many sides as 0x38 says.
  2. One item, the first there is of: the one at 0x58, which no map file has; the one at 0xA4
     (0x4217bd); and in as many cases of 100 as 0x36 says, one that is rolled by the level at 0x39 and
     the kind at 0x3A (0x448790). So a creature that carries an item never gives a rolled one.
- The line is `global.txt` 467 "You found %lu gold!", 490 "You found %d gold and an item (%s)!" or, without
  gold, 471 "You found an item (%s)!", for two seconds. The name is the "Not identified name" of
  `items.txt`: "Axe" for Snergle's Axe. An item whose ID/Rep/St is 0 is known as it is put away
  (0x47d697). With neither gold nor an item there is no line. The sound is 200, once for the gold
  (0x41f066) and once for the item (0x47d7de).
- The item goes to the selected member, or to the first of the others with room for it (0x47d680).
  When nobody has room it goes on the pointer (0x487750).
- Item 506 sets quest bit 184 and item 455 bit 185 (0x421835-0x421866). `quests.txt` calls them "Quest
  item bits for seer". The scripts that take the items clear the bits, and none asks for them.
- Then 0xA4 is cleared (0x42188f) and the state is 11, gone (0x44c050). So a body gives nothing twice. Only
  after a rolled item the body stays in 10 cases of 100 (0x42198a), and can be searched again.
- A body that nobody searched stays on the map, and its item with it. When the party leaves, the
  records of all creatures are kept whole, 0x224 bytes each (0x48b35a indoors, 0x46cd8b outdoors), and read
  again when it comes back (0x48c08f, 0x46dc7b). A creature without hit points that is not gone is dead
  again (0x455728, 0x46e8b1), and the walk back to where it started leaves out the dying, the dead and the
  gone (0x408f80).
- A refill takes the creatures from the map's own file ("Refills"). So whoever carried an item lives
  again and has it again, whether or not the body was searched.
- A kind without a picture of a dead one leaves no body. Its dying pictures run to their end. As it
  then becomes dead (0x401b8a, 0x405efd, 0x4065a9, 0x40739e) the picture is looked up (0x44c1ec); without
  one the creature is gone at once, its gold with it. Its item, from 0x58 or 0xA4, falls where it died
  (0x44c204-0x44c381, "Things on the ground"). Seven kinds have no such picture, or one called `null`
  that `SPRITES.LOD` does not have. By their numbers in `monsters.txt` they are 25-27 and 28-30 (devils),
  49-51, 55-57 and 58-60 (Air, Fire and Water Elementals), 148-150 (Patrol Units) and 151-153 (Sea
  Serpents). Of the thirteen only the Devil of Baa is one of them.
- A creature that the party leaves while it is dying becomes dead by the same routine as the map is
  loaded again (0x455743, 0x46e91c). So one of these kinds is gone then too, and its item lies there.
- The build looks for the picture of a dead one that each row of `DMONLIST.BIN` names, and marks
  the creatures whose picture is not there (`bodiless` in `world.json`). The viewer treats them as the game
  does. It does not roll the item of the Treasure column, and has no limit to what the party can
  carry.

Things on the ground (read from `MM6.exe`)
- An item on the ground is a loose object, as a missile in flight and an explosion are: a record of
  100 bytes, up to 1000 of them from 0x5c9ad8. The object list (`DOBJLIST.BIN`) says what each is. In the
  record: + 0 `u16` the object's number, + 2 `u16` its place in the object list, 0 for no object
  (0x463901), + 4 `i32[3]` position, + 0x10 `i16[3]` velocity, + 0x1a `u16` flags, + 0x1e `i16` its age in
  ticks, + 0x24 the item (28 bytes: `i32` its number first, its flags at + 0x14, of which 1 is
  "identified"), + 0x58 `i32[3]` where it started.
- The files of the maps have 348 of these records. Three have place 0, so there is nothing. The other
  345 are items on 26 maps, from the Temple Gong alone in `t1` to 72 things in `cd2`; New Sorpigal
  has 42. None of them is identified.
- An item is shown by the picture of its object. The one that falls from a creature becomes the
  object whose number is the item's "Sprite Index" in `items.txt` (0x44c2f0-0x44c31c).
- It falls with every tick (0x4638d0; 0x4623f0 indoors, 0x462de0 outdoors), unless the object list has
  flag 0x20 for it, and lies on the floor or the ground under it. In the files of the maps nearly
  all of them lie there already; four bones in `t3` are stored 256 above their floor. Outdoors one
  that comes to a tile of water (flag 2 in `DTILE.BIN`, 0x47215d) is gone with a splash (0x462e5b,
  0x4637ac). None is stored over one: the herbs by the sea are on tiles of shore. An item stays for any
  length of time: only objects with flag 4 run out (0x463918), and no item has it.
- What has flag 0x10 in the object list cannot be picked up: missiles, explosions and splashes. The
  click (0x420792), Space (0x45bb66), the name in the status bar (0x41f57e) and the box of the right button
  (0x4116ac) all pass over it. Nothing that the files of the maps put on the ground has it.
- A click picks an item up from less than 512 away (0x4207b2), by the depth at which it is drawn, as a
  body is searched. The line is `global.txt` 471 "You found an item (%s)!" for two seconds, with the
  "Not identified name" of `items.txt` (0x4207fc). Item 506 sets quest bit 184 and item 455 bit 185
  (0x420825, 0x42083e). The item is put away as one from a body is, with sound 200 (0x47d680), and the
  object is gone (0x42abd0). Gold on the ground (an item of type 0x12) would go to the party's gold (0x4207d0);
  no map file has any.
- Space (0x45bd12) does the same with the nearest thing that can be used in the middle of the
  picture, 100 pixels wide, up to 512 away (0x45b93f). It leaves items alone while one is on the
  pointer (0x45bb97).
- The status bar names an item under the pointer however far off it is. Nearer than 512 and with
  nothing on the pointer it says `global.txt` 470 "Get %s" (0x41f589-0x41f5c8). The name is the "Not
  identified name" unless the item is identified (0x448660).
- What lies on the ground is kept with the map ("Refills"). As the map is loaded again, objects with
  flag 0x10 in the object list go, and so do those with bit 8 at + 0x1a, which the party itself has
  put down from the pointer (0x42094d; 0x409110). A refill brings what the map's own file has, and
  nothing else: what a creature has left is gone with it.
- In the viewer an item lies at once on what is under it, on water too. E or a click picks it up from
  as near as a body is searched; Space jumps there. The party's list has each kind of item once, so a second herb
  of a kind goes from the ground and changes nothing. The box of the right button on an item,
  Telekinesis on one (0x427b98), and putting something down are not there.

People with the party (read from `MM6.exe`)
- The game keeps a record of 60 bytes for each person, at 0x6aef28 + 60 x number. Whoever is with
  the party has the flag 0x80 in the dword at + 8 (0x6aef30 + 60 x number). Each person has their
  own, so any number of them can be along.
- Scripts reach it by the variable `NpcHired` (0xd6), whose value is the person's number. Compare is
  true when that person has the flag (0x440041), whoever else has it. Set (0x440869) and Add
  (0x441346) do the same: they set it. Subtract clears it (0x442298). None of them touches anybody
  else's.
- When the whole party falls, those whose Join column in `NPCdata.txt` is not 0 (+ 0x1c, by the
  order of the columns) lose the flag (0x453d08). Everybody whom a script puts with the party has
  0 there, so they all stay.
- A building does not show a person who has the flag (0x43c1f0, "Who is there" above). The viewer
  still shows them there.

Nicolai slips away (read from `MM6.exe`)
- Event 20 of `Global.evt` takes Nicolai (person 13) away from the party that sneaked him out of
  the castle (quest bit 90) and gives the quest to find him (bit 95). No topic and no other script
  leads to it: the code starts it, by the dword 0x4d50a4.
- It is set to 1 as the Rest screen closes (0x42bc4b, in the message 0x71: Exit Rest, Esc, the end
  of a rest, an encounter), whether or not anybody rested, and by every trip (0x4962cc in 0x496180:
  a coach or ship, walking on, training).
- It is looked at each time the world is drawn (0x410808), while no other screen is up (0x4bcdd8
  is 0; else it stays set). It is then put back to 0, and the event runs (0x43c7c0 with event 20,
  0x41084e) if quest bit 90 is set (0x43fdc0) and person 13 is with the party (the byte 0x6af23c,
  "People with the party"), whoever else is. So a rest or a trip before he joined does not count,
  and no hours have to pass after it: opening and closing the Rest screen is enough.

Town Portal (read from `MM6.exe` unless marked otherwise; positions on the 640x480 screen)
- The spell (number 31, at 0x425d3e) at Master posts message 0xc3, which opens the
  book: a window of the whole screen, kind 9 (0x42f125). Opening it plays 230
  ("openbook", 0x40d01e) and makes the Exit button: 55 x 17 at (360, 332), status
  "Exit" (`global.txt` 79). The picture `townport` is loaded at 0x40dd11.
- Drawn at 0x40ebd0, in this order: `book` (460 x 344) at (8, 8); `tabexit` at
  (360, 332), colour 0 see-through; `border5` at (7, 8) and `border6` at (461, 8);
  then for the Town Portal (0x40ec5d) `townport` at (8, 8), see-through at its edges
  so the book's binding shows; `tabexit` again; and the title, `global.txt` 10 "Town
  Portal", in `book2.fnt`, centred over x 8-468 at y 30 (22 below the opening), colour
  0 (taken to be the font's own white). Nothing is lit under the mouse.
- The six towns are buttons made at 0x40dd34 from four tables of int16 by town: x at
  0x4bcae4, y at 0x4bcaf0, width at 0x4bcafc, height at 0x4bcb08. A box of w from x
  takes x to x + w - 1. In button order: New Sorpigal (346, 280, 62, 31), Mist (360,
  186, 46, 42), Silver Cove (318, 121, 52, 26), Free Haven (223, 156, 51, 30),
  Blackshire (113, 150, 51, 33), White Cap (192, 81, 54, 30). Over one the status bar
  says "Town Portal to %s" (`global.txt` 35) with its name (546, 554, 552, 547, 549,
  551); there is no sound.
- A click (0x42e5e3) leads to a row of the table of places at 0x4c1f98: button 0 to
  row 3, 1 to 2, 2 to 4, 3 to 1, 4 to 0, 5 to 5. A row is 20 bytes: x, y, z (int32),
  yaw, pitch (int16) and the map's row of `MapStats.txt` (int32, read as int16). On
  the map one is in, the party is only moved; another map is loaded with the place as
  the target of a `MoveToMap`. Then 20 spell points are taken (209 if there are not
  enough, the move has happened all the same) and message 0x71 closes the book, with
  231 ("closebook", 0x40cdc5). Esc and the Exit tab send 0x71 too.
- No town is ever left out: no quest bit, visit or skill is tested. Below Master the
  spell does not open the book but goes straight to the last town whose map had a
  building entered (byte 0x908cfb, set at 0x43c3d8). Not traced: the right mouse
  button over the book, and the cursor.

Travel by coach and ship (read from `MM6.exe`)
- The routes are 36 records of 32 bytes at 0x4c3f20: the map (u8, its 1-based place in
  the directory of `Games.lod`, which is sorted by name: 26 `Outa1.odm` ... 36
  `Outd2.odm` ... 40 `Oute3.odm`, 52 `zarena.blv`); whether it runs on Monday ...
  Sunday (u8[7]); the days it takes (int32); where the party arrives, x, y, z (int32);
  its facing (int32, 0-2047); and a quest bit that must be set for the route to be
  offered (int32, 0 for none: the Queen Catherine's three routes need 168, the
  Adventure's to Silver Cove 179).
- Which routes a building has: three bytes per building from building 48 at
  0x4c43a0, route numbers; a number repeated is one route. Buildings 48-56 are the
  stables, 57-67 the docks (68, the Enterprise, has none). Building 48 has route 0,
  49 routes 1-3, 50 4-6, 51 7-9, 52-57 one each (10-15), 58 16-18, 59 19-21, 60 22-24,
  61 25-27, 62 28-30, 63-67 one each (31-35).
- The table differs from the text of `2DEvents.txt` in places: the Royal Lines to Free
  Haven run Tuesday and Saturday (the text: "S,Tu"), the Windrunner to Silver Cove
  Tuesday and Thursday (the text: Tu, F); "Bootleg Bay East" (the Zephyr, the
  Adventure) and "Bootleg Bay West" (the Tsunami) are both `outd2`, arriving at
  (6923, 11118, 161) facing 512 and at (875, 3945, 161) facing 1024.
- The name in a route's line ("%d days to %s", `global.txt` 404) is a line of
  `global.txt` per route, set at 0x49cc60 into 36 pointers at 0x9dde24: 545 "Castle
  Ironfist", 546 "New Sorpigal", 547 "Free Haven", 548 "Arena", 549 "Blackshire", 550
  "Kriegspire", 551 "White Cap", 552 "Silver Cove", 553 "Darkmoor", 554 "Mist", 158
  "Bootleg Bay East", 555 "Bootleg Bay West", 556 "Volcano", 557 "Hermit's Isle", 559
  "Island North", 560 "Island South". (The text table's pointers start at 0x56b830, line n at
  0x56b830 + 4n.)
- 0x49cda0 tells whether a building has a route today: for each of its three, the flag
  of `day % 7` (day = the dword at 0x908d1c), and the quest bit if there is one.
  Drawing the list (around 0x49d150) leaves out the routes that fail the same two
  tests. Where no line was drawn, the game writes `global.txt` 561 "Sorry, come back
  another day" in their place (0x49d4b1): in the list's box, centred in its 174 rows, in
  the colour of a line the mouse is not on, and not a button.
- Choosing one (0x49d6d9): a dword at 0x908d50 is compared with the price first
  (taken to be the gold; not traced); the day is tested again; on the map the party is in it is only moved to
  the arrival place and facing, another map is loaded with them as the target. Then
  the days are added (0x49d920): the route's days, less 2 for a hireling of
  profession 35 by coach, and by ship less 2 for profession 8, 3 for 9 and 2 for 45;
  either way less 1 for profession 44; at least 1. Times 1440 minutes, so the hour
  stays the same (0x496180 adds minutes). Then a member of the party speaks (0x488ca0,
  a method of the character that reads the speech table at 0x4c22f0: 71 by coach, 72 by
  ship; these are not numbers of the sound table) and the game waits 1.5 or 2.5 seconds.
- The calendar: the party's time is a 64-bit count at 0x908d08 (party record 0x908c70
  + 0x98), 128 to a real second, each worth 30 game seconds (float 0.234375 at
  0x4b9374), so a game day takes 48 real minutes. New Game (0x485f40) sets it to
  0x21c00, 9:00 on day 0. 0x4880a0 splits it: day of the month (days % 28) at
  0x908d1c, week of the month at 0x908d18, month (0-11) at 0x908d14, year 1165 +
  months / 12. Months have 28 days, so `day % 7` is the weekday and day 0, the first
  of January 1165, is a Monday (the first flag of a route).
- The clock: besides running every frame (0x4880a0 adds the frame's counts, the dword
  at 0x4d519c, then works out the date and hour from it), it is moved on at once in
  these places, each its own way:
  - 0x496180 (below): walking on (0x42c15b), a coach or ship (0x49d9b0) and training
    (0x49a040, which passes time to a set hour).
  - 0x487980 (`__fastcall`, minutes in ecx): over 240 minutes it first sends the
    creatures back (0x408f80, under "Resting and waiting"); then it adds minutes x 256
    counts and calls 0x4880a0 (the frame's counts and the date, as above) and 0x47c120
    (ecx 0x6297a8, not traced). The Rest screen calls it: 6 minutes a drawn frame for a
    rest or a wait (0x41d345), 60 to 65 minutes when an encounter breaks a rest
    (0x42c7c1), and what is left at once when the screen is closed (0x42bb92).
  - When every member is unconscious or dead (0x453d87) the game adds a week, 0x276000
    counts, itself, and sets the byte 0x908d6c, the days without rest, to 0. It does not
    work out the date again, so the next frame's 0x4880a0 counts a day as after any other
    jump ("Days without rest", under "Conditions").
  - 0x43c5d5, in the script interpreter, adds a year, 0x7620000 counts (not traced).
  - 0x406700 adds 426.67 counts (float at 0x4b9370), 100 game seconds, and works out
    the date again (0x4880a0; not traced).
- 0x496180 (`__stdcall`, a 64-bit count of game minutes) multiplies the minutes by 7680
  (0x1e00) and by 1/30 (float at 0x4b9410), so 256 counts a minute, and adds them to
  0x908d08; clears the dwords 0x90e7d8 and 0x90e814 (not identified); works out the
  date again, so that 0x4880a0 counts no day of a trip as one without rest: seconds at
  0x908d28, minutes at 0x908d24, hours at 0x908d20, then the week, day and month of the
  month and year as 0x4880a0 does, and the year (1165 + months / 12) at 0x908d10; calls
  0x484d40, the party's rest and heal (under "Resting and waiting"), so every trip and
  every training heals the party; sets the dword 0x4d50a4 to 1 ("Nicolai slips away"); then, for each of the four members (0x161c bytes each from
  0x908f34), sets its recovery (the word at member + 0x137c, which 0x482c80 sets after
  a member acts) and the dword at member + 0x1618 (the daily spells, under "Spells") to 0; and last
  calls 0x484980, which picks each member's expression from its worst condition (the
  order at 0x4c276c, conditions at member + 0x1380 + 8 x n).
- Scripts read the calendar in `Compare` (0x43fe40, a function of variable and value; jump
  table of bytes at 0x440634, of addresses at 0x440510): `Hour` (0x12) is the hour of the
  day, `DayOfYear` (0x13) days % 336 + 1 (0x43ff39), `DayOfWeek` (0x14) days % 7 (0 =
  Monday), `Month` (0xE2) the month from 0 (the dword at 0x908d14, 0x43ff21; the Shrine of
  Luck's `Month` 6 is July), each tested for equality; every variable without a case of its own (0x440195) is tested with
  >=. So the Temple of the Sun's tests of `Hour` against 2100, 2000, 600 and 500 never
  hold.
- Scripts count days with six counters, `DayCounter1` to `DayCounter6` (variables 0xd8 to 0xdd),
  each a 64-bit time at 0x90e19c + 8 x variable, so from 0x90e85c. Set (0x44108e) and Add
  (0x441ec0) both write the clock (0x908d08) there, whatever the value; Subtract writes 0
  (0x4429c9). Compare (0x44036c) takes the day of the clock less the day of the counter, so it is
  the midnights in between that count, not the hours, and tests the difference with >=
  (0x440195). A counter that is not set is 0: it counts from the first day of the game. New Game
  (0x485f40) clears the record they are in, 0xfca8 bytes from 0x908c98. Only events 79 and 80 of
  `Global.evt` use one ("Stable prices").

Stable prices (read from `MM6.exe`; what no script says of the quest to fix them, 116)
- Lady Fleise's script gives the quest and sets `DayCounter1` (event 79 of `Global.evt`). It asks
  for quest bit 117, which no script sets, and pays 25,000 gold, or 5,000 from the 31st midnight
  on (event 80). The nine keepers and bit 117 are in the game's own code.
- As a building opens, 0x498490 makes the buttons of its list by the kind of building. For
  stables and boats (0x49927a) those are the three routes, messages 0x43 to 0x45. In stables (kind
  0x1b, so not on a boat) a fourth, message 0x4a, is added while quest bit 116 is set and bit 99 +
  the building's number is not (0x4992aa). So bits 147 to 155 are the word of the stables 48 to 56.
- The fourth line is drawn (from 0x49d127) below the routes with the text of topic 99 of
  `NPCtopic.txt` (the pointer at 0x6a7990; topic i is at 0x6a7678 + 8i, line i of `NPCtext.txt` at
  0x6a767c + 8i). It is not tested against the day (0x49d15e), so it stands alone when no coach
  leaves, and without "Sorry, come back another day", which is written only when no line was
  drawn.
- Choosing it (0x49d575) sets the keeper's bit (0x43fdf0), makes line 136 of `NPCtext.txt` (the
  pointer at 0x6a7abc) what is said, and tests bits 147 to 155: with all nine set it sets bit 117
  (0x49d6bd). It plays no sound. It then posts message 0x71, as Esc does, which goes one step
  back (0x42bcc4, 0x4a4aa0): the party stays in the building, and the list is made anew without
  the topic. What was said stays on the strip until a building is opened again, which clears it
  (0x43c422).

Light by the hour (read from `MM6.exe`)
- The night's share (0x47b910, kept as a float at 0x6a5a08; 0x46e9f0 takes the same one
  for colours): 1 before 5:00 and from 21:00, (60 - minutes) / 60 from 5:00 to 6:00,
  minutes / 60 from 20:00 to 21:00, 0 between. The dword 0x61a968 is 1 in full night.
- The sun (0x47bfe0, worked out anew when the minute changes, 0x46a1a6): an angle of half a
  turn x (minutes since 5:00) / 960, its place (cos, 0, sin): in the east at 5:00,
  overhead at 13:00, in the west at 21:00. The light's direction, its negative, is at
  0x68a4b4.
- Light is a shade from 0 to 31: the palettes (0x47c440) have their colours' value, in HSV,
  times 1 - shade / 31 (float at 0x4b9520).
- A face's own shade is 20 - 20 x (its normal . the sun), at least 0 (0x4694e0, 0x469c00);
  the ground beyond the map takes 23 - 20 x that, at most 20 (0x479f5e). While it is not
  full night no shade is over the dword 0x68a444 (0x46b863, 0x46ba65), which is 20 x (1 -
  m / 480) without its fraction, m the minutes since 5:00, or to 21:00 after 13:00: 20 at
  5:00 and 21:00, 0 at 13:00, when nothing is shaded at all.
- As night falls and ends, d the distance in game units, faces and ground (0x46b8f0) are
  their own shade + (27 + d / 32) x the night's share, at most 27; sprites (0x46b760) their
  own + (20 + 11 x d / the view distance) x the share; the sky 27 x the share; all with the
  limit above.
- In full night the shade is 27 x d / 1024, 27 from there on: what is near the party is as
  light as by day, what is 1024 units away has 13 % of its brightness. The party's torch
  spell (0x908ee4, its power 0x908eec) multiplies the 1024. The sky is at 27.
- A face or a sprite with the bit 2 of its attributes (0x46b6c4) is never shaded.
- Indoors none of this is read; only the arch follows the hour there.
- Fog (0x47c270, called when the party walks on to a map, 0x42c248, and when a day counts,
  0x4883d3): three bytes for each outdoor map at 0x4c1f18, the map's column + 5 x its row,
  are the chances in a hundred of a fog that begins at 4096 units and is full at 8192, one
  from 0 to 4096 and one from 0 to 2048 (0x61a988, 0x61a98c; bit 0 of 0x61a978 is on while
  there is one), drawn by day only. The viewer has no such fog.
- Music (0x454fcf): a map entered outdoors from 21:00 (hour > 20; not before 5:00) plays
  the CD's track 13 instead of its own. The viewer plays the map's own.

The sky over an outdoor map (read from `MM6.exe`)
- Chosen as the map loads (0x46df0d), whatever sky the map's file names: `sky01` the first
  time the party comes to it. After that the sky it had (its name is kept with the map, at
  + 0x604d8) stays if the day of the month is that of the last visit (its time, 0x689c78, is
  saved when the party leaves, 0x44f487): the same day, or that day of another month. On
  any other day it is chosen again: rand() % 100 < 20 takes one of the 7 numbers at 0x4c1898
  (2, 5, 10, 13, 16, 18, 19: heavy clouds, most of them), else one of the 9 at 0x4c1874 (1,
  3, 6, 7, 8, 9, 12, 14, 15), with how many there are at 0x4c18b8 and 0x4c18b4, for
  "sky%02d".
- There is no other sky at night: the day's clouds are drawn dark. `sky_nit1`, `sky_nit2`
  (stars) and `sky_sns1` (a sunset) are in `bitmaps.lod`, but the program does not name
  them. It loads pictures of the moon and the sun (`LUN1-4`, `LUN1-2`, `LUN3-4`, `LUNFULL`,
  `LUN-SUN`; 0x47be50) and draws none of them.
- With the sky's detail off (0x629734) a gradient takes the picture's place (0x4728d0, its
  200 steps worked out at 0x46e9f0 into 0x6298a6): from 81, 121, 236 down to 153, 193, 237 by
  day, from 0, 0, 0 to 11, 41, 129 at night, between them by the night's share.

Travel on foot (read from `MM6.exe`)
- The outdoor maps are the squares of a grid: `outa1` ... `oute3`, columns A to E from
  west to east, rows 1 to 3 from north to south (Sweet Water is A1, New Sorpigal E3).
- Every frame outdoors (0x45c560) the party's x and y are compared with -22528 and
  22528 (0x5800). Past either, the map beside is named from the current one (0x47bca0:
  "out%c%c.odm", the column one less for x < -22528 and one more for x > 22528, the row
  one more for y < -22528 and one less for y > 22528, so a corner leads to the map
  diagonally beside). If there is none (the edge of the world), or one of the bits 0x8c
  of the party's flags at 0x90e838 is set (not identified), x and y are put back to
  the border; else the game opens its transition screen (0x43a4e0).
- The screen: `evpan004` as its panel and `outside` as its picture, as for a way through
  no building, "Leave %s" (`global.txt` 410, the current map's name) as its title in the
  status bar. Drawn by 0x43a630: the destination's name from `MapStats.txt` at the top
  (493, 126 wide), and in the question box "It will take %d days to travel to %s."
  (`global.txt` 128), an empty line and "Do you wish to leave %s?" (126).
- The days (0x43a5d0, 0x43a732): 5; 4 with a Guide hired (profession 5), less 2 with a
  Tracker (6), 3 with a Pathfinder (7) and 1 with an Explorer (44); at least 1.
- Yes (0x42c0d1): the days go by (days x 1440 minutes, 0x496180, which also rests and
  heals the party). Then the party eats one food a day, or what it has (0x4875a0). With
  no food (0x42c1c4) or less than the days take (0x42c17b) every member, the dead too, is
  Weak from now, over an earlier time (one who was not says speech 0x19, 0x488ca0), and
  the byte 0x908d6c, the days without rest, goes up by one. The new map is
  loaded, the party's x and y are moved 45056 (0xb000) back across the line they crossed
  (x < -22528 gets 45056 added, and so on), z is the floor there (0x472040), and the
  facing stays.
- No (0x42c2e8): x and y are put back to the border, -22528 or 22528.

Conditions (read from `MM6.exe`; the viewer's `party.gd`)
- Each member keeps 17 conditions, condition n at member + 0x1380 + 8 x n: the clock's
  64-bit count when it began, 0 while the member does not have it. 0x4458b7 fills the
  table of their names at 0x970c34 from `global.txt`, in this order: 0 Cursed (line 52),
  1 Weak (241), 2 Asleep (14), 3 Afraid (4), 4 Drunk (69), 5 Insane (117), 6, 8 and 10
  poison (166), 7, 9 and 11 disease (65), 12 Paralyzed (162), 13 Unconscious (231), 14
  Dead (58), 15 Stoned (220), 16 Eradicated (76). A member without any is "Good" (98).
  6 and 7 are light, 8 and 9 medium, 10 and 11 severe, by what a rest leaves of the
  points (0x484d40, under "Resting and waiting").
- The worst (0x484980, which picks each member's face): the first the member has in the
  order of the 17 int32 at 0x4c276c: Eradicated, Stoned, Dead, Unconscious, Asleep,
  Paralyzed, 11, 10, 9, 8, 7, 6, Insane, Drunk, Afraid, Weak, Cursed. Its expression (the
  jump table at 0x484cf0): Cursed 2, Weak 3, Asleep 4, Afraid 5, Drunk 6, Insane 7, a
  poison 8, a disease 9, Paralyzed 10, Unconscious 11, Dead 98, Stoned 12, Eradicated
  99; but an expression 0x22-0x24 the face shows runs to its end first. A member without
  a condition shows the faces of one at ease (0x4849da, not traced). The picture of an
  expression (0x489060): the first 10-byte DPFT record whose first u16 is the
  expression (expression 1 when none is), its second field the number of the picture,
  `<face>NN` (0x41a7a0). The build copies expressions 1, 3, 4 and 11 (at ease, Weak,
  Asleep, Unconscious) of the party's four faces, and the gravestone `dead`.
- The tests of the list, each looking only at the conditions named. The viewer's tests
  read only Asleep, Unconscious and Dead. Besides them Weak has effects, and every
  condition has its share of the statistics (under "Weak"):
  - Can act (0x4876e0): none of Asleep, Paralyzed, Unconscious, Dead, Stoned and
    Eradicated.
  - Can be hit by a creature (0x4219b0): none of Paralyzed, Unconscious, Dead, Stoned
    and Eradicated. A sleeper can be hit.
  - Shares a kill's experience (0x421520): none of Unconscious, Dead, Stoned and
    Eradicated.
  - Hit by a burst (0x430b50), and rested and healed (0x484d40): none of Dead, Stoned and
    Eradicated.
- A blow (0x47fee0, `__thiscall` on the member, with the damage and its kind): Asleep
  ends (its time set to 0), and the damage less the member's resistance to its kind
  (0x47f670) comes off the hit points. Below 1, the member is Dead if the hit points and
  its Endurance (0x482e80(3) and the word at member + 0x20) together are below 1, else
  Unconscious. Either is set to the clock only while its time is 0: a member killed by a
  later blow keeps Unconscious with the time of the first, and one killed at once never
  has Unconscious. A blow that kills, or that leaves -10 hit points or fewer, sets the
  flag 2 of the item the dword at member + 0x1434 names (taken to be the armour worn,
  broken; not traced). If the hit points changed it calls 0x488ca0(0x18, 0) (not
  traced). It returns whether it killed. 0x488793 makes a member Dead in the same way
  once its hit points are down to minus its full ones.
- A party whose every member cannot act wakes (0x453e3d) with every condition gone: 0x24
  dwords from member + 0x1380 are set to 0, the 17 conditions and the dword pair after
  them.
- Weak: a Weak member's blow, arrow, and Fireball or meteor on a creature do half (under
  "Fighting"; the party takes a Weak caster's burst whole). It changes no statistic: the
  seven tables of 18 bytes from 0x4c27b4 to 0x4c2820, the percentage of a statistic kept
  for each worst condition, are 100 for Weak and Asleep (Afraid, Drunk, Insane, the
  poisons and the diseases lower some). A Cursed member's blow or missile is lost half
  the time (0x430ec2, 0x43152d). Also set by: walking on without food (0x42c17b,
  0x42c1c4; under "Travel on foot"), days without rest (0x488261, below), a party
  spell's end (0x4889ca, taken to be Haste), and a creature's special attack (0x480010,
  through the table at 0x481a00 after a Luck roll: Weak at 0x480fe6, Asleep at 0x481074,
  unless an item protects). Read besides by a temple (0x49daf6: a member with a
  condition, or without full points, needs healing) and by spells (0x423910, 0x4270a0,
  0x42730f, 0x427a96, 0x427b1f).
- The clock's routine, once a frame (0x4880a0), counts the members who can act
  (0x488959). If none can and the screen is not the Rest screen (0x4bcdd8 is not 5),
  the first member in the party's order who is Asleep wakes (0x488ad9), the dead
  included, one a frame; with nobody asleep the party is lost (the dword 0x6199c0 is set
  to 8 at 0x488b1b; the dword 0x55bd98 also does it, not traced). A selected member who
  cannot act gives the selection to the next one up (0x487780 at 0x488b42), and a party
  spell whose caster cannot act ends (0x488a90, not traced further).
- Days without rest (in 0x4880a0, 0x4881c4-0x4883e9). It keeps the hour and the day of the
  month it worked out last (0x908d20, 0x908d1c). A day counts when the hour is now 3 or
  later and either was before 3 or the day of the month is higher than it was: as the
  clock passes 3:00, once a call however much time passed since the last, and not from
  the 28th to the 1st when both hours are 3 or later. Then the byte 0x908d6c goes up by
  one (0x48824d). At 1 nothing else comes of it. From 2 on:
  - Every member who is not Weak becomes Weak at the clock's time, the dead too
    (0x488261).
  - The party eats one food (the dword 0x908d2c; 0x48828c). Without any, every member's
    hit points become hp / (days + 1) + 1 instead, the dead's too, the division towards 0
    (0x4882d3).
  - From 4 on (0x48830c), for each member: 0x484520 ends what for a time raises its
    numbers: it clears the bonuses of the member record ("The member record": the words
    of the stats, armour class and level at +0x16 to +0x34 but not the age's, those of
    the resistances at +0x1256 to +0x1266, the bytes +0x1570 to +0x157b), and the dwords
    +0x38 to +0x58 and +0x1368 to +0x1378 (not identified). The viewer ends every bonus
    but the age's here, at a rest and on a trip, and leaves the 2000 spell points of its
    own Shift+K. Then, if the member is not Dead, Stoned or Eradicated: rand() % 100 <
    5 x days makes it Dead, with 0 hit points and spell points; if not, a second rand() %
    100 < 10 x days makes it Insane, unless it is.
  - The same daily code takes the party's reputation (0x908d48) times 0.99 (the
    double at 0x4b9550), held to -1500 to 1500, and clears the dwords 0x90e7d8 and
    0x90e814, a dword in each 60-byte record from 0x6aef5c (as many as the dword
    0x6ba534 says) and the dword at member + 0x1618 (the daily spells); of these the
    viewer has only the last.
  - Back to 0: a rest as it begins (0x42c874), so one that lasts past 3:00 ends with 1;
    every trip by coach, ship or on foot and every training (0x496180, through 0x484d40 at
    0x485113); and the week when nobody can act (0x453d8d). A rest an encounter breaks
    does not reach 0x42c874. Up by one: walking on without the food (0x42c1b5, 0x42c1fe).
  - A new game starts with 1: 0x485f40 clears the party's record from 0x908c98 on, the
    byte and the hour last worked out with it, sets the clock to 9:00 and calls 0x4880a0
    (0x48632f), which sees an hour before 3 become 9. So the first 3:00 already makes a
    party Weak that has not rested.
  - Nothing else writes the byte directly (0x4034dd, not traced, also calls 0x484d40).
- Asleep is read besides by a delayed speech, said only by a member who can act
  (0x4868e1), the turn-based queue (0x404d0f), and a spell sharing hit points among
  those who can act (0x427144, taken to be Shared Life). Choosing a member (0x42021e)
  tests only the recovery: a sleeper chosen loses the selection at the next frame.
- Scripts (the interpreter at 0x43c948): ForPlayer (0x43cf82) picks who the Compare,
  Set, Add and Subtract after it act on: 0-3 that member, 4 Current (the selected
  member; rand() & 3 while nobody is), 5 All, 6 Random (rand() & 3 for each command). A
  script starts at Current while a member is selected, else at Random (0x43c87c). All
  runs Set, Add and Subtract on every member (Set 0x43d281), and Compare is true when it
  is for one of them (0x43d05a); the jump tables are at 0x43e4dc and 0x43e4a4.
  Variables 0x57 + n are condition n (`Condition0`-`Condition16` in `tools/mm6/evt.py`;
  the code writes member + 0x10c8 + 8 x the variable), 0x68 the worst (`MainCondition`):
  - Compare of a condition (0x440338) asks whether the member has it, whatever the value.
    Set (0x440fc4) and Add (0x441dc3) give it with the clock's time, over an earlier one,
    whatever the value, and play sound 20001; Subtract (0x442965) ends it, with the same
    sound.
  - Compare `MainCondition` (0x440346) is true for a member without a condition, else when
    its worst's number (0x482d30) is at least the value. Set (0x441025) and Add (0x441e23)
    end every condition (0x24 dwords from member + 0x1380); Subtract (0x442a16) does
    nothing.
  - Eight wells and fountains that raise a member's statistics or resistances for good by 5
    or 10 then Set a condition, value 0, on the drinker, the first time and every time after:
    severe disease (`Condition11`) in `outb2` (events 101 and 102), Dead (`Condition14`) in
    `outc1` (106, 107) and `outb1` (105), Eradicated (`Condition16`) in `outb1` (103) and
    `outb3` (100, 101). By the code above that gives the drinker the condition, and it is
    meant to: a [walkthrough of the game](https://rpggamers.com/walkthrough/might-and-magic-vi-solution)
    says the same of all eight. The seven that give 2 Set no condition, and the Shrine of the
    Gods (`outb3`, 103: 20 to every statistic and resistance) Sets `MainCondition`, which ends
    them all.
  - A failed search of `GLOBAL.EVT` event 442 also leaves the member Dead (439's Weak), and so
    does the cauldron of `d19` a member who is not Cursed. Only `icons.lod` holds the scripts.

What scripts read and change of a member (read from `MM6.exe`; the viewer's `events.gd`,
`party.gd` and `member.gd`)
- The switches on the variable are 0x43fe68 for Compare, 0x440834 Set, 0x441303 Add and
  0x44212f Subtract; the first jumps through the bytes at 0x440634 (by variable - 1), the
  others through 0x4411c0, 0x441ff0 (by variable - 1) and 0x442ae4 (by variable - 3). They
  act on the members ForPlayer chose ("Conditions", above), and a Compare is true when it
  is for one of them. The numbers are the member record's; the variables' own are in
  `tools/mm6/evt.py`, whose names for Speed, Accuracy and the resistances these switches
  prove: 0x24 `BaseSpeed` is +0x24, 0x25 `BaseAccuracy` +0x28, and 0x2e-0x32 are Fire
  +0x1254, Electricity +0x125c, Cold +0x1258, Poison +0x1260 and Magic +0x1264.

  | Variable | Compare: at least the value | Set | Add | Subtract |
  |---|---|---|---|---|
  | HP | the hit points | the value | up to the full ones | a blow of the value, of no kind (0x47fee0) |
  | SP | the spell points | the value | up to the full ones | down to 0 |
  | HasFullHP, HasFullSP | full or more, whatever the value | fills them | fills them | nothing |
  | BaseMight ... BaseLuck, a resistance | the base | the value | up to 255 | the value less |
  | MightBonus ... LuckBonus, a resistance's Bonus | the bonus | the value | up to 255 | the value less |
  | CurrentMight ... CurrentLuck | the statistic as worked out (0x47d960 and on) | the bonus, as MightBonus ... | the same | the same |
  | BaseLevel, LevelBonus, ACBonus | the base or the bonus | the value | up to 255 | the value's low byte less |
  | AC | the armour class as worked out (0x482700) | nothing | nothing | nothing |
  | Age | the age as worked out (0x482920) | the age bonus | adds to it | takes from it |
  | Skill0 ... Skill30 | the whole byte, so that Expert counts 64 more and Master 128 | up to 63: no mastery, the level's bits or the value's; above: the value as the level, its top bits joined to the mastery's | up to 63: as Set; above: the level 60, the mastery kept | the value from the byte |
  | PlayerBit | the member has that bit (+0x1530; 0x44016e) | sets it | sets it | clears it |

- Set keeps only the low byte of the value, but for hit points, spell points and age. A
  bonus can be below 0. Hit points above the full ones, as when a bonus has ended, stay.
- Set and Add of a skill test the value against 63 (0x440fa1, 0x441d89). Up to 63 both do
  the same: the mastery goes, and the value's bits join the level's (`(byte & 0x3f) |
  value`). Above 63 Set replaces the level and the value's top two bits join the mastery's
  (`(byte & 0xc0) | value`), and Add adds the value's low byte to the level up to 60, which
  is then always 60, and keeps the mastery. The authors probably meant a value up to 63 for
  the level and a higher one for the mastery, and swapped the two masks; the viewer does as
  the code does. The one script that writes a skill is event 61 of `sci-fi`, Set Skill7
  (Blaster) 1 for All, which gives a member without the skill level 1, Normal, either way.
- Some of the scripts that raise a statistic or a resistance for good ask a PlayerBit first
  and set it, so each helps every member once: `outb1` 103 and 105, `outb2` 101 and 102,
  `outb3` 100, 101 and 103, `outc1` 106 and 107, `d18` 91 and `t7` 75. The others have
  other limits, such as a base below 15 and a count kept by the map (`oute3` 110).
- Add HasFullHP and HasFullSP also clear the member's bonus to its full hit points
  (+0x1578, +0x1579) or spell points (+0x157a, +0x157b): 0x44153f, 0x4415a4. Nothing in
  the viewer gives that bonus but Shift+K, whose 2000 spell points stay.
- CheckSkill (op 0x2B, case 0x43c94f) is another question than Compare of a skill. Its record
  holds the skill (+5), the mastery (+6), the level (+7, int32) and the step to jump to
  (+0xb). It is true when the level alone, the low six bits of the byte, is at least the level
  asked for, and the mastery is the one asked for: 0 asks for none, 1 for Expert (0x40), 2 for
  Master (0x80) (0x43ca65-0x43ca98; the jump is at 0x43ca9e). So a Master fails where Expert is
  asked for, and an Expert's 64 do not count, as they do in Compare.
  - It asks the members ForPlayer chose (table 0x43e474): one of the four (0x43c988), the
    selected one (0x43c9ac), all (0x43c9c8) or a random one (0x43ca2b). For all four the code
    has a fault: it tests one byte four times, at the place in the party where the last
    instruction for All stopped (0x43c9d9), which can be past the fourth member (0x43d1c8). No
    script asks it so, and the viewer takes any of the four.
  - One script uses it: event 1 of `t7`, a door, for Perception 8 of the selected member. The
    other doors there that ask (events 2-18, 20 and 21) do so with Compare Skill26 4, which any
    Expert passes. A door that is refused deals damage (DamagePlayer, op 9 at 0x43d575, a blow
    of 0x47fee0); in the viewer that is a line of text.
- `Skill28` (Thievery) has no case in any of the four: Compare is false and the rest do
  nothing. No script asks for it.
- Set of hit points below 1 leaves the member as it is; the clock's routine makes it
  Unconscious at the next frame (0x4887ca). No script does this, and the viewer does not.
- `MightAtLeastBase` ... `LuckAtLeastBase` (0xce-0xd4) are for Compare alone (0x440408 and
  on). No script asks for them, and the viewer does not know them.
- Sound 20001 plays with every Set, Add and Subtract of them but those of the age, the
  armour class and the full points, which are silent.
- What ends the bonuses, but not the age's, is 0x484520, called from two places only: a
  rest as it begins and every trip (0x484d83, "Resting and waiting"), and each day from the
  fourth without a rest (0x488317, "Days without rest").

Resting and waiting (read from `MM6.exe`; the message switch is the one at 0x42b348)
- The frame's Rest button is a tent: `BUTTCAMP`, box 525, 399, 30 x 61 (made at
  0x418cd1), hint `global.txt` 182. It and the key R send message 0x68. (The frame's
  key T sends 0xcb, the Calendar's; 0x418a0d, under "The Calendar".)
- 0x68 (0x42c5c2) opens the Rest screen unless the game is turn based (478), or bit
  0x08 or 0x80 of the party's flags at 0x90e838 is set (479), or a hostile creature is
  near (480). The movement code sets 0x08 while the party stands on nothing, in the air
  (0x46678c outdoors, 0x464d98 indoors), and 0x80 over water while a party spell is on
  (taken to be Water Walk; 0x466b12). Turn based and the flags are tested before the
  creatures. A refusal shows its line in the status bar for 2 seconds (0x442bd0 keeps a
  status line edx x 1000 ms) and the active member says speech 13.
- Near (0x42a680): a creature (548-byte records from 0x56f478) whose state is not 4, 5
  or 11 (dying, dead, removed) and whose hostility byte (+0x3e) is not 0, with the quick
  distance (0x445420) from its middle to the party under 2560 indoors, 5120 outdoors
  (the dword at 0x6107d4 is 1 indoors, 2 outdoors).
- The screen's state: the dword 0x4d4718 (0 nothing, 1 a wait, 2 a rest), the minutes
  still to pass at 0x4cb684, the food a rest takes at 0x4d4724; its screen number
  (0x4bcdd8) is 5.
- Opening (0x41d560): sounds stop (0x48fb40(-1, -1)) and the world stands still
  (0x420db0); unless a rest is going on, the tent is shown pressed (a window of type
  0x5a, which plays 75, the click of the frame's buttons); state, minutes and food are
  set to 0, 0, 2. Outdoors the food is 0x47c160(x, y, z): 2 in the air (flag 0x08) and
  on water or on a model (0x45e2e0); else by the kind of ground under the party, the
  `tileset` of the first tile of the square's tileset in `DTILE` as for the footsteps
  (0x46e1a0; a square under tile 90 has record 0, no kind), through the switch at
  0x47c201: 0 grass 1, 1 snow 3, 2 desert 5, 3 cooled lava 4, 6 badlands 4, 7 swamp 3,
  any other kind 2. Indoors it stays 2. Hirelings of professions 0x1d and 0x30 take 1
  off, of 0x1e 2; it is at least 1. The hourglass starts at picture 11 (the byte
  0x4bd148). It loads `restmain`, `restb1`-`restb4` and `restexit`, makes a 640 x 480
  window (0x419320) and its buttons (0x41a170(window, x, y, w, h, 1, 0, message, 0,
  key, hint, picture, 0); the pictures are the pressed looks, the raised ones are part
  of `restmain`):

  | Button | Box | Message | Key | Picture |
  |---|---|---|---|---|
  | Rest & Heal 8 Hours | 27, 161, 225 x 37 | 0x61 | R | `restb4` (with the food's box) |
  | Wait until Dawn | 64, 243, 154 x 27 | 0x6d | D | `restb1` |
  | Wait 1 Hour | 64, 275, 154 x 27 | 0x60 | H | `restb2` |
  | Wait 5 Minutes | 64, 307, 154 x 27 | 0x5f | M | `restb3` |
  | Exit Rest | 283, 308, 154 x 37 | 0xa7 | none | `restexit` |

- Drawing (0x41d920, in `create.fnt`, white): `restmain` at 8, 8; the opening's corners
  over it at 7, 8 and 461, 8; the landscape `TERRA%03d` (444 x 108; the hour x 10 + the
  minutes / 6, so 240 for the day) at 16, 26; the hourglass `hglas%03d` (80 x 116) at
  271, 164, one picture further each drawn frame, 0-119; "Rest & Heal 8 Hours" (183) in
  the middle of the 171 pixels from x 27, halfway down the button; the food at y 170,
  ending at x 247 (`\r392%d`: in a line, `\rNNN` puts the rest of it to end NNN pixels
  left of the window's right edge, x + w - 1, the dword at window + 0x10; 0x4437b0);
  237, 239, 238 and 81 in the middle of their buttons; 236 "Wait without healing" in the
  middle of the 185 pixels from x 48, halfway down the 22 from y 210; the time `%d:%02d
  %s` at 368, 168 (12 hours, 0 shown as 12, the halves of the calendar); "Day" (56),
  "Month" (146) and "Year" (245) at x 350, y 190, 222 and 254, each with its number
  ending at x 449 (`%s\r190%d`: the day and the month counted from 1). Then, while a
  rest or a wait goes on, a step.
- A step (0x41d330), once a drawn frame: with 6 or more minutes left, 6 pass
  (0x487980) and 6 are taken off; else every member's Asleep (member + 0x1390) is
  cleared, what is left passes, and it is over: after a rest the screen closes
  (0x4190d0), the world goes on (0x420df0), the screen number goes back to 0 and
  outdoors 0x47bfe0 and 0x47c150 run (not traced); after a wait the screen stays open.
- The waits (0x5f at 0x42c507, 0x60 at 0x42c565, 0x6d at 0x42c8d2): during a rest
  "You are already resting!" (477) and sound 27; else the button shows pressed (type
  0x5a: sound 75), the state is 1 and the minutes 5, 60, or to dawn: 0x488bd0(hour) x
  60 - the minutes, where 0x488bd0(h) is 5 - h before 5 and 29 - h from 5 on (dawn is
  at 5:00, and from 5:00 it is a day away). A wait going on is replaced.
- Rest & Heal (0x61 at 0x42c67d): the button shows pressed (type 0x62, which has no
  drawing of its own; taken to make no sound); during a rest or a wait 477 and sound
  27; with less food than it takes (the dword 0x908d2c) 482 and sound 27. Else every
  member is made Asleep, and an encounter is rolled with the map's row of
  `MapStats.txt` (0x446bd0; 56-byte rows from 0x55f628; a map without a row takes one at
  random): if rand % 100 + 1 is at most its encounter percentage (+0x24, "Enc"), a second
  rand % 100 + 1 picks the slot: 1 up to M1 (+0x25), 2 up to M1 + M2 (+0x26), else 3 (M3
  is not read), and 0x454bd0 (below) brings its group in near the party. With one come,
  the member rand & 3 wakes, even a dead one, 60 + rand % 6 minutes pass, the state is
  set to 0 (0x42c7d4) and the screen closes (message 0x71, which with state 0 clears
  nobody's Asleep: the others sleep on), and "Encounter!" (481) shows for 2 seconds with
  sound 227 `encounter`; no food is eaten and nobody heals. Else the food is eaten
  (0x4875a0), the state is 2, 480 minutes are to pass, the party rests and heals at once
  (0x484d40), the byte 0x908d6c is set to 0 and every member is Asleep again.
- Bringing an encounter in (0x454bd0, `__fastcall`: the map's row, the slot; it returns the
  slot, or 0 when none can come, and the rest then goes on):
  - The map must have a creature that can be hit (0x409170) and is not a plain peasant
    (kind (number - 1) / 3 is not 40, 41 or 44), however far away.
  - It makes a spawn point of radius 32 and the slot as index, at a random place, and
    tries up to 100: a distance d and an angle of rand % 2048 from the party's x and y.
    Outdoors d is 512 + rand % 1024, the z is the floor there (0x45e2e0), and the place
    is taken only if it is within the radius + 256 of the middle of one of the map's
    models, seen from above by the quick measure (0x445360; the middle at +0xac and the
    radius at +0xb8 of the model's 188-byte header). The code reads like a test turned
    round (0x454dcb sets the flag that ends the search at a model, 0x454df0 goes on
    without it), but so it is: in open country nothing ever breaks a rest.
    Indoors d is 256 + rand % 512, and the place must be in the party's sector
    (0x48c3d0) with a floor (0x45dd10) within 1024 of the party's z.
  - The count is looked at last, so a place found by the 100th try is not used either.
  - 0x455910 fills the spawn point as it does the map's own ("Filling a monster spawn
    point"): a slot without a creature brings none, but the rest is broken all the same.
- Exit Rest (0xa7 at 0x42e55f) shows its button pressed (type 0x60, no sound) and sends
  0x71. 0x71 on the Rest screen (0x42bb84; Esc too): with a rest or a wait going on,
  what is left passes at once (0x487980) and Asleep is cleared; the pictures are freed,
  the state and the minutes set to 0, and the dword 0x4d50a4 to 1 ("Nicolai slips away").
- 0x484d40, the party's rest and heal: the 16 spells on the party (0x908e34) and on
  each member (member + 0x1268) go through 0x44aa60, and 0x484520 ends what for a time
  raises the members' numbers ("Days without rest", under "Conditions"). Every member not
  Dead (member + 0x13f0), Stoned (+0x13f8) or Eradicated (+0x1400) loses Unconscious
  (+0x13e8), Drunk (+0x13a0), Asleep (+0x1390), Afraid (+0x1398) and Weak (+0x1388), and gets its full hit
  points (+0x1414) and spell points (+0x1418, full from 0x482090). Then severe poison or
  disease (conditions 10, 11) leaves a quarter of both, medium (8, 9) a third, light (6,
  7) half; Insane (+0x13a8) leaves no spell points. Last the faces (0x484980), and the
  byte 0x908d6c is set to 0. (Condition n is at member + 0x1380 + 8 x n.)
- Creatures go back (0x408f80): every creature that is not dying, dead or removed (states
  4, 5 and 11), and has neither of the timers at +0x114 and +0x124 running, is put where
  it started (+0x92 to +0x7e) with its full hit points (+0x5c to +0x28). It stands (state
  0, no speed, its picture from 0x44c140) and faces the way at +0x6c, or if that is 0 a
  random one, 256 + rand % 256 of 2048. Then the hostility (+0x3e) of every creature, those
  passed over too, is set back to its kind's (0x56c19a + 72 x the monster's number). It is
  called:
  - by 0x487980 when more than 240 minutes pass at once. On the Rest screen that is only
    when Exit or Esc passes what is left; the steps are 6;
  - as a map is loaded, unless bit 0x2000 of the dword 0x6107d8 is set (0x455447,
    0x469e5b; "Refills");
  - when the whole party has fallen (0x454095), after the week. If it fell in New Sorpigal
    the map is not loaded again (0x453efd), so nothing refills;
  - as a Town Portal leaves for another map (0x42e751 from the book, 0x425f5b by the spell
    below Master). To a town on the map one is in, it is passed over (0x42e66f, 0x425e59).
  A trip does not call it (0x496180): a ship that lands on the map one is in, the Tsunami,
  leaves the creatures where they are.
- During a rest the selection (0x4d50e8) stays as it was, the gold frame with it, and
  the clock's routine wakes nobody (the Rest screen is up).
- Elsewhere: a hit (0x47fee0) wakes the member hit (clears Asleep). The code at
  0x42f31f, of another message (taken to be a room at an inn), sets the state to 2,
  opens the screen and waits until 6:00 (to dawn and one hour more), going on through
  the rest's heal.

The Calendar (read from `MM6.exe`; positions on the 640x480 screen)
- The frame's Calendar spine is a button made at 0x418a0d: box 588, 263, 30 x 87,
  message 0xcb, key T, hint `global.txt` 78, picture `BUTTBK4`.
- 0xcb (0x42eacf): a screen that is open is closed (0x4190d0), the world stands still
  (0x420db0) and the sounds stop (0x48fb40(-1, -1)); then a window of the whole
  screen, kind 9, with the message as its book (0x419320), and a window of kind 0x63 at
  588, 270 for the spine. Kind 0x63 (drawn at 0x41021f) draws the button's picture at
  the window's place, with no sound: the pressed spine is 7 pixels below the button's
  box.
- Kind 9 is a book (0x40d210): the sounds stop, 0x40cfe0 plays 230 `openbook` and loads
  `book`, `pagemask`, `TABEXIT`, `TABSPELL` and `mapbordr`; the Exit tab is a button
  at 360, 332, 55 x 17, message 0x71, no key, hint `global.txt` 79; the screen number
  (0x4bcdd8) is 3. Then by the book (message - 0xb1, the switch at 0x40d28c) its own
  pictures: for the Calendar (0x40da9b) `time_bg` and the moon of each of five phases,
  `moon_new`, `moon_4`, `moon_2`, `moon_2` again and `moon_ful` (pointers at 0x4cb130).
  It makes no other button.
- Drawing (0x40ebd0, then 0x40ed20 for the Calendar): `book` at 8, 8; `TABEXIT` at 360,
  332, see-through; the opening's corners at 7, 8 and 461, 8 (0x417dc0); `time_bg` (360
  x 300) at 47, 22; the moon of the phase (76 x 77) at 282, 198; the title, `global.txt`
  525, in `book2.fnt` centred over the window (8, 8, 460 wide) at y 22 in it, as the
  Town Portal's (0x443b40). Then six lines in `book.fnt`, in the colour 0x4b in red,
  green and blue (made at 0x40ed49; 0x40aab0 paints a letter's body in it and keeps its
  shadow), through 0x4435f0(window, x 70, y, colour, text), which puts them at the
  window's x + 70 and y + y. The y of line k is 55 + k x (2h - 6), h the height of
  `book.fnt` (25): 63, 107, 151, 195, 239, 283 on the screen. Each is
  `%s\t100:\t110...`: its name, a colon 100 pixels from where the line starts and what
  follows at 110 (0x443745: `\tNNN` puts the pen NNN pixels right of the line's start,
  and lines after a line break start there too).
  - Time (526): `%d:%02d %s - %s`, the hour of 12 (above 12 less 12, 0 as 12), the
    minutes, am or pm (from 12:00 on), and the part of the day: through the byte table
    0x40f04c and the switch at 0x40ee39, hours 0-4 and 21-23 Night (567), 5 Dawn (55),
    6-19 Day (56), 20 Dusk (566).
  - Day (56): `%d - %s`, the day of the month from 1 and the weekday, the day of the
    month % 7 (0x4d5048, Monday first).
  - Month (146): `%d - %s`, the month from 1 and its name (0x4d5018, lines 415-426,
    copied at 0x40f070).
  - Year (245): the year (0x908d10).
  - Moon (530): the phase's name. The phase is the byte of the day of the month (0-27)
    in the table at 0x4bc1dc: New on the 1st-3rd, Quarter 4th-7th, Half 8th-10th, Three
    Quarter 11th-14th, Full 15th-17th, then Three Quarter, Half and Quarter again to the
    28th (0 0 0 1 1 1 1 2 2 2 3 3 3 3 4 4 4 3 3 3 3 2 2 2 1 1 1 1). The names (0x4cb218,
    set at 0x40c540) are `global.txt` 150, 171, 102, 169 and 92; the same byte picks the
    picture, so a three quarter moon shows `moon_2`, the half moon's.
  - Location (531): the map's name in `MapStats.txt` (0x446bd0 looks up the map's file),
    or "Unknown" (0x4bcd80) for a map without a row. Every map of the game has one.
- Keys go to the buttons of the windows from the top down, and the search stops at the
  first window of the whole screen (0x417f90, called for every typed key at 0x45456e).
  On the book that is the Exit tab alone, which has no key, and the key-down switch
  (0x454592) has none for T: T and R do nothing while the Calendar is open. That switch
  has cases for Enter, Ctrl, Esc, Page Down, End, the arrows, Delete, F1 and F4; what
  they do on a book, but for Esc, was not traced. With a screen open (0x4bcdd8 not 0)
  a click goes to the first window from the top that holds the point (0x41f1e6), which
  is the book: the frame's buttons are not reached. Esc and the Exit tab send 0x71,
  which closes the book with 231 `closebook` (0x40cdc5).

The Spellbook (read from `MM6.exe` unless marked otherwise)
- The frame's Cast Spell button (0x418c78): 30 x 61 at 491, 399, message 0x69, key C, hint
  `global.txt` 38, picture `BUTTCAST`. 0x69 (0x42cd0c) does nothing with nobody selected
  or while the selected member recovers (member + 0x137c). Else the world stands still
  (0x420db0), the button shows pressed at its place, the screen number is 8, and a window
  of the whole screen, kind 0x12, opens the book (0x40cfe0: the sounds stop, 230
  `openbook`).
- A member's open page, 0 Fire ... 8 Dark, is its byte + 0x152e; its quick spell + 0x152f.
- A school's twelve pictures are `%s%03d` (0x4bcba4) with the names at the nine pointers
  0x4bc3d8, `fire`, `air`, `wtr`, `earth`, `sprt`, `mind`, `body`, `lite`, `dark`: 000 its
  emblem, 126 x 82, and 001-011 its spells. Their places are four tables of 9 x 12 int32,
  a school's emblem and then its eleven spells: the names' x 0x4bc3fc and y 0x4bc5ac, the
  pictures' x 0x4bc75c and y 0x4bc90c. Spirit's emblem is at 48, 18; Spirit Arrow's
  picture at 195, 27 and its name's place 176, 89.
- The buttons (0x40ce30), in this order; a click goes to the first one made that holds the
  point (the list from + 0x4c on by + 0x30, 0x41f25e):
  - the eleven spells, known or not, 100 x 60 from their pictures' corners: message 0x56,
    0x4f under the mouse;
  - the Tab key, message 0x33 (0x42cb53): the next page the member has;
  - a tab for each school whose skill byte is not 0: 50 x 34 at 410, 13 + 35 x school,
    message 0x57, hint the school's name (`global.txt` 87, 6, 240, 70, 214, 142, 29, 133,
    54);
  - Set Quick Spell, 55 x 17 at 301, 332, message 0x58 with 0, and the emblem, 126 x 82 at
    48, 18, with 1; both 0x4e under the mouse;
  - Exit, 55 x 17 at 360, 332, message 0x71, hint `global.txt` 79.
- Drawing (0x40ddc0): `book` at 8, 8; `pagemask` over it, see-through; `TABSPELL` at 301,
  332; `TABEXIT` at 360, 332; the opening's corners (0x417dc0); the emblem; for each spell
  the member knows its picture and its name; the tabs, `tab1b` ... `tab9b` for the open
  page at x 414 and `tab1a` ... `tab9a` for the others at x 421, all at y 13 + 35 x school.
- A name is the spell's full name in `spell.fnt` (16 high), broken into lines of at most
  100 pixels, each centred in the 100 from the name's x + 6, the first at the name's y - 5
  (0x443b40). The lines are 11 apart for a school's first eight spells and 9 for the last
  three. It is black, the selected spell's red (255, 15, 15), the quick spell's blue (15,
  15, 255), and (235, 15, 255) if it is both.
- A click on a spell (0x42cc75) that the member does not know does nothing. The first
  click selects the spell, without a sound; a click on the selected one closes the book
  and casts it (0x422000). A click on a tab (0x42cbfe) opens that page with nothing
  selected and sound 204 or 205 (`TurnPageU`, `TurnPageD`) at random; the open page's own
  does nothing. The Exit tab and Esc send 0x71: closed, with 231 (0x40cdc5).
- Under the mouse the status bar says "Select %s" (486) for a spell, or "Cast %s" (485) for
  the selected one, with its full name (0x42c9d1), and nothing for one the member does not
  know; for Set Quick Spell "Set %s as the Ready Spell" (483) with a spell selected, else
  484; for the emblem 584 (0x42c948).
- Set Quick Spell (0x42ca8d; the tab at 0x42cac9) keeps the selected spell as the member's
  quick spell and closes the book, with 231; the member speaks (0x488ca0, reaction 12). The
  spell's own sound does not play: 0x488bf0 only reads it and the next one from `Audio.snd`
  into a buffer of the member's (0x48e380), so that they are at hand. With nothing selected
  it plays 203 `fizzle` and the book stays. The emblem (0x42ca93) clears the quick spell and
  the selection, with 203.
- The quick spell's key, S by default (0x42b167), does something only with no screen open and
  a member selected. With a quick spell and points enough for it, by the table at 0x4bdd6e
  at the member's mastery, it sends message 0x19, the cast (0x42c453: nothing while the
  member recovers; then 0x422000, as from the book). With none or too few points it sends
  0x17, the attack, as the A key does.
- A click on a creature that is not dead, with Ctrl down (0x420b2d), sends 0x19 too, if the
  selected member's quick spell is one of the 47 aimed at a creature (0x421f70, with a byte
  for each of the spells 2 to 99 at 0x421f98, 0 for these): 2, 4, 6-11, 13, 15, 18, 20, 22,
  24, 26, 28, 30, 32, 34, 35, 37, 39, 41-45, 58, 61-63, 65, 70, 76, 80-82, 86, 87, 90-93,
  95-97 and 99. With any other, or none, nothing happens, however near the creature is;
  with too few points the cast is refused with line 586. A dead creature is searched
  before Ctrl is looked at.
- A spell's record in memory is 28 bytes at 0x56abd0 + 28 x spell: its name, short name,
  description and the texts for Normal, Expert and Master (`spells.txt`), at + 0x18
  what resists it, and at + 0x19 its spell points at Normal, Expert and Master.
- The right button held on a spell the member knows (0x42ca07 notes the spell under the
  mouse, 0x41185b draws) shows a box with its description (0x40c580), anew every frame, so
  it follows the mouse from spell to spell:
  - The box (0x40f710, as the creature's) is 460 wide at x 90, and 30 below the mouse, or at
    y 30 with the mouse lower than y 250. One that would reach below the screen goes 30
    above the mouse instead, but not above the screen (0x40fae0). It is 68 higher than its
    text, 150 at least.
  - The spell's picture from the page at 17, 17. Its name in `arrus.fnt`, RGB(255, 255, 155),
    at y 12 in the middle of the 328 pixels from x 120.
  - The text in `smallnum.fnt` from 120, 44, in those 328 pixels, lines 11 apart: the
    description, an empty line, then "Normal", "Expert" and "Master" (`global.txt` 431,
    433, 432), each with what it adds (the format at 0x4bcb5c): the colon 3 pixels and
    the text 10 pixels right of the widest of the three words, further lines under the
    text.
  - In `comic.fnt`, in the middle of the 96 pixels from x 12: the school's name at y 75, and
    under it "SP Cost" (522) and, 16 lower, the points at the member's mastery from the
    record above, so 1 for Static Charge at Expert. "SP Cost" is 28 and the font's height
    above the box's foot.
- Text (0x442f50 breaks it, 0x4435f0 writes it from the left, 0x443b40 in the middle): a line
  is narrower than its room, never as wide; it breaks at the last space, and two spaces stay
  two. A tab with three digits moves on to that pixel of the line, where the lines that
  follow start too. The space before a text's first letter is neither measured (0x442dd0)
  nor drawn (0x443847, 0x4439a8); the one after its last letter counts. The letters are
  those of Windows' code page 1252, curly quotes and dashes among them.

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
- Not traced: creature sounds, the party's voices.
- Inferred from the art alone: where the health and spell bars (`hitsfull`, `manafull`)
  and the gem (`buttgem`) sit beside a portrait, where numbers and status text sit in
  their fields, that `mapback` is the small map's indoor background (it lines up with the
  arch at (14, 24)), and that `mapdir1`-`mapdir8` run anticlockwise from north-east.
- Taken from how later games of the series are known to work, not traced here: small
  map zoom steps of 512, 1024 and 2048 (65536 units shown as that many pixels), `lucida`
  for the status bar and `smallnum` for food and gold.

