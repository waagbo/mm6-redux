# TODO

# Missing Features

What keeps each quest of the game's quest table (`quests.txt`, the 52 bits with a quest
text) from being solved in the viewer. Traced from the game's own data: who gives the quest
and who takes it back (the dialogue script `global.evt` and the people's topics), what that
person's script checks before it clears the quest (an item, a rescued person, a flag), and
where that comes from (a chest, the ground, a map's script, or nothing in the files, which
means a creature carries it). The maps built today are `oute3` New Sorpigal, `d01`
Goblinwatch, `d02` Abandoned Temple, `d18` Gharik's Forge, `oute2` Misty Islands, `d07`
Silver Helm Outpost, `outd3` Castle Ironfist and its five dungeons (`d03` Shadow Guild
Hideout, `d05` Snergle's Caverns, `d06` Dragoons' Caverns, `d11` Corlagon's Estate, `t1`
Temple of Baa), the towns `outd1` Silver Cove, `outc2` Free Haven, `outb2` Blackshire
and `outc1` Frozen Highlands, and `outd2` Bootleg Bay and its four dungeons (`d04` Hall of
the Fire Lord, `t2` Temple of the Fist, `t3` Temple of Tsantsa, `t4` Temple of the Sun).

## Quests

Every quest given in New Sorpigal, Castle Ironfist, Mist and Bootleg Bay has a scenario in
`tests/quests_test.gd`. Those that cannot be solved yet are in its `BLOCKED` list, with
the first thing in the way below; `make quests` checks that each stops exactly there.

### Solvable, proven by `make quests`

- Quest #81 (show Sulman's letter to Andover Potbello)
- Quest #82 (bring the letter to Wilbur Humphrey)
- Quest #83 (the Goblinwatch combination)
- Quest #84 (the Chime of Harmony from the Temple of Baa)
- Quest #111 (drink from the Fountain of Magic in Bootleg Bay, for Albert Newton)
- Quest #125 (the Enemies List from the Silver Helm Outpost, for the Constable of Mist)
- Quest #126 (the candelabra from the Abandoned Temple)
- Quest #128 (Andrew Besper's harp from the Dragoons' Caverns)
- Quest #134 (destroy the evil crystal in the Temple of the Fist, for Winston Schezar)
- Quest #138 (rescue Sharry from the Shadow Guild Hideout)
- Quest #139 (rescue Angela from the Abandoned Temple)

### Every map built, not yet proven

These need nothing the viewer lacks, as far as the scripts show. Bootleg Bay is reached
by ship: the Zephyr from Castle Ironfist or the Adventure from the Misty Islands.

- Quest #112 (the Crystal of Terrax): Albert Newton offers it after #111; the crystal is
  in chest 9 of `d11` Corlagon's Estate (the self-test takes it). Its test stops in `d11`:
  the bot's way to the chest crosses the teleport pads of events 69 and 70, which send the
  party back and forth, and it does not walk round them yet.
- Quest #88 (rescue Melody Silver, return her to Wilbur Humphrey): she joins in `d07`
  Silver Helm Outpost (event 56), and Wilbur is in the Throne Room in `outd3`. Its test
  stops in `d07`: the bot does not climb the stairs to her yet. Their steps start inside
  the wall and come out as the party climbs (the switch, event 21, brings out the first
  three; each step's plate, events 22 to 42, the next; event 46 at the foot takes them all
  back). Quest #89 starts with #88 and stops there too.
- Quest #110 (the Hourglass of Time for Albert Newton): the Key to Gharik's Laboratory is
  in chest 1 of `d07`, the hourglass in chest 5 of `d18` Gharik's Forge behind the lever
  that takes the key (event 16), and Albert is in the Throne Room in `oute2`. Its test
  stops in `d18`: the levers are on a lower level, reached by the tile of event 43, which
  lies behind doors 41 to 53; buttons (events 33 to 40) move them in pairs, and the bot
  does not solve that yet.
- Quest #125 (evidence against the Silver Helms for the Constable of Mist): the Enemies
  List is in chest 3 of `d07`, and Charles D'Sorpigal is in the Town Hall in `oute2`.

### Blocked by a map that is not built

- Quest #96 (the Third Eye) lacks access to map `oracle` Oracle of Enroth: the eye is in the
  well of `outd3` (event 231), but Nicolai only offers the quest after the Oracle has
  spoken (event 77). Its test stops before that, at the coach to Free Haven (see Features:
  walking from one map into the next).
- Quest #98 (capture the Prince of Thieves) lacks access to map `sewer` Free Haven Sewer
  (the prince, event 8). Lord Anthony Stone in `outc1` Frozen Highlands is built.
- Quest #113 (destroy the Devil's Outpost) lacks access to map `zdwj02` Devil Outpost
  (entrance on `outb1`). Osric Temper in `outc2` Free Haven is built. The Devil Plans are
  in no chest: a creature carries them (see Features: what creatures carry).
- Quest #115 (defeat the Warlord) lacks access to map `d16` Warlord's Fortress (the
  Discharge Papers, chest 11). Its entrance on `outd1` and `outc2` are built.
- Quest #116 (fix the prices of all 9 stables) lacks access to the stables of the towns
  that are not built. Lady Fleise in `outd1` Silver Cove is built. The flag it checks (bit
  117, "visited all the stables") is set by no script (see Features: the game's own code).
- Quest #119 (Altar of the Moon) lacks access to map `t5` Temple of the Moon (the altar,
  event 27; its entrance on `outc2` is built). Lady Fleise in `outd1` is built. It also
  needs SpeakNPC, and resting to wait for midnight (the clock runs; see Features).
- Quest #120 (end winter for Lord Stromgard) lacks access to map `outb1` Kriegspire (the
  Hermit's Hut). Stromgard in `outc1` Frozen Highlands is built.
- Quest #121 (the Dragon Tower keys) lacks access to map `d15` Icewind Keep (the keys,
  chest 5). Its entrance on `outc1` is built.
- Quest #124 (kill Snergle) lacks access to map `outc3` Mire of the Damned (Avinril
  Smythers). Snergle, who carries the axe, is in `d05` Snergle's Caverns, which is built.
  It also needs what creatures carry (see Features).
- Quest #129 (Ethric's skull) lacks access to map `d14` Tomb of Ethric the Mad (Ethric
  carries it). Its entrance on `outc2` and Gabriel Cartman there are built. It also needs
  what creatures carry (see Features).
- Quest #131 (deface the Monolith's altar) lacks access to map `d13` The Monolith (the
  altar, event 24). Its entrance on `outd1` is built.
- Quest #136 (rescue Emmanuel) lacks access to map `t8` Temple of the Snake (event 25). Its
  entrance on `outb2` is built.
- Quest #137 (the lost artifact, Mordred) lacks access to map `d10` Dragoons' Keep (chest
  10). Its entrance on `outc2` is built.
- Quest #141 (destroy the werewolves' altar) lacks access to map `d17` Lair of the Wolf
  (event 54). Its entrance on `outb2` is built.
- Quest #143 (the Pearl of Putrescence for the Ghost of Balthasar) lacks access to map
  `d17` Lair of the Wolf. The pearl is in no chest (a creature carries it), and the ghost
  only speaks through SpeakNPC. It needs what creatures carry and SpeakNPC.
- Quest #144 (the jewelled egg) lacks access to maps `cd3` Castle Kriegspire (chest 2;
  entrance on `outb1`) and `outb1` Kriegspire (Emil Lime).
- Quests #162, #163, #164, #165 (the four memory crystals) lack access to maps `oracle`
  Oracle of Enroth (entrance on `outc2`, built), `t6` Supreme Temple of Baa, `cd1` Castle Alamos,
  `cd2` Castle Darkmoor and `cd3` Castle Kriegspire.
- Quest #166 (the Control Cube) lacks access to maps `pyramid` Tomb of VARN (chest 1;
  entrance on `outb3` Dragonsand) and `oracle`.
- Quest #200 (a cure for Slicker Silvertongue) lacks access to map `t7` Superior Temple of
  Baa: the Letter from Zenofex is in its chest 7, and the entrance is on `outb1`. Wilbur
  Humphrey in `outd3` is built. Its test plays #86 first and stops where #86 does, at the
  coach to Free Haven.
- Quest #201 (the letter to the High Council) lacks access to map `t7`. Slicker
  Silvertongue, in the High Council in `outc2` Free Haven, is built. Its test plays #200
  first.
- Quest #204 (destroy the Book of Liches) lacks access to maps `cd2` Castle Darkmoor (event
  34; entrance on `outc3`) and `outc3` Mire of the Damned (Terry Ros).
- Quest #219 (Twillen's statuettes) lacks access to maps `outa1` Sweet Water, `outb1`
  Kriegspire, `outb3` Dragonsand and `outc3` Mire of the Damned (one statuette each; the
  one in `outd2` Bootleg Bay is built). Twillen in `outb2` Blackshire is built.
- Quest #235 (Arcane Magic from Archibald) lacks access to map `oracle`: the Oracle gives the
  quest (event 77). Archibald in the King's Library in `outd3` is built.

### Blocked by a missing feature only

- Quests #86 (Lord Kilburn's Shield from Blackshire), #107 (the Sacred Chalice, for Temple
  Stone in Free Haven; it is in the cabinet of `t4`, event 13), #114 (Chadwick's
  nomination, Osric Temper and Chadwick Blackpoole in Free Haven), #122 (reset the Dragon
  Towers of `oute3`, `oute2`, `outd1`, `outc2`, `outb2` and `outc1`) and #140 (Sherell,
  for Carlo Tormini in Free Haven; she joins on the floor of event 30 in `t3`) lack walking
  from one map into the next (see Features): their maps are built, but the party cannot
  get to Free Haven. #86 has a test, which stops at the board of Royal Lines in `outd3`.
- Quest #89 (slay Longfang Witherhide) lacks what creatures carry. The Dragon Claw is in no chest:
  Longfang carries it, in `zddb01` Dragon's Lair (entrance on `outc3`), which is not
  built either.
- Quest #105 (Stonecutter and Carpenter for Temple Stone) lacks hiring by profession (see
  Features). Its maps, `outc1` Frozen Highlands and `outc2` Free Haven (Temple Stone,
  event 19), are built.
- Quest #118 (Altar of the Sun) lacks SpeakNPC and resting (see Features). The altar
  and Lady Fleise are in `outd1` Silver Cove, which is built; the altar answers on days 76,
  161, 247 and 329 of the year, which the clock reaches, but only by travelling or by
  playing on for days without resting.
- Quest #90 (entertain Nicolai) and quest #95 (find him and bring him back) lack
  resting. Nicolai slips away "while you were resting": event 20 is started
  by the game's own code, not by any script. The Circus (house 166), where he is found,
  stands in `outb2` Blackshire and the other circus towns on given days of the year.
- Quest #130 (the spider queen's heart) lacks what creatures carry, although its maps are
  built. The heart is in no chest: the Queen Spider in `d02` Abandoned Temple carries it.
  The party can fight her now, but her body gives nothing.
- Quest #145 (unward the Fire Lord's doors) lacks SpeakNPC (see Features): the Lord of
  Fire gives the quest and takes it back only through it. The Hall of the Fire Lord
  (`d04`) is built: its two wards each take an Amber (item 482) once quest bit 41 is set.

## Features


- **Walking from one map into the next.** The party cannot cross a map's edge into the
  map beside it. In the game that is how a party first gets to Free Haven: Royal Lines in
  Castle Ironfist goes there only once the party has been there (quest bit 178, set when
  `outc2` loads, event 212), and every other way to Free Haven, Blackshire, the Frozen
  Highlands and Silver Cove leaves from Free Haven (the Adventure from Mist goes to Silver
  Cove only after a visit too, bit 179, `outd1` event 223). Every quest that goes through
  Free Haven waits for it: the tests of #86, #96, #200 and #201 stop at the Royal Lines
  board, and #105, #107, #114, #122 and #140 need it too.
- **What creatures carry.** The party fights in real time (#36), but a body gives nothing:
  the item a creature carries is not rolled. Quests #89, #113, #124, #129, #130 and #143
  need an item that only a creature has. Also, `tools/extract.py` does not decode the item a map's creature
  holds (the map files' creature records), so the Spider Queen's Heart, the Dragon Claw,
  Snergle's Axe, Ethric's Skull, the Devil Plans and the Pearl of Putrescence appear
  nowhere in `extracted/`. Needed before those quests can be checked at all.
- **SpeakNPC opens a conversation.** The viewer only says "X speaks to you." The game
  shows that person with their topics. Quests #118 and #119 are handed in this way
  (Loretta Fleise by telepathy, NPCs 305 and 306), #143 is given and handed in this way
  (Ghost of Balthasar), and so is #145 (Lord of Fire).
- **Hired people as the game keeps them.** The viewer holds `NpcHired` as one number: a
  second rescue replaces the first, and `Compare NpcHired` asks "at least this number",
  not "is this person with the party". Rescues and escorts that depend on it: #88, #95,
  #98, #136, #138, #139 and #140. The two hire windows of the frame stay empty, so a hired
  person cannot be talked to (Nicolai at the Circus, #95).
- **Hiring by profession.** Townsfolk in the street cannot be talked to or hired, and
  `HasNpcProfession` is not checked. Quest #105 needs a Stonecutter (63) and a Carpenter
  (64) with the party at Temple Stone (`outc2` event 19).
- **Resting, and the rest of the calendar.** The game's clock runs (from 9:00 on Monday
  1 January 1165, a game day in 48 minutes, travel adds its days), coaches and ships keep
  their timetable, and scripts compare `Hour`, `DayOfYear`, `DayOfWeek` and `Month` for
  equality, as the game does. Missing: resting and waiting (the game's Rest screen), which
  #95, #118 and #119 need to reach their hour or day; the light and the sky of the hour;
  opening hours; and maps refilling after their "Refil Days".
- **What the game does in its own code.** Two quest steps are in no script: bit 117
  ("visited all the stables", #116), and event 20 (Nicolai leaves while the party rests,
  #95). Both have to be found in `MM6.exe`.
- **Promotions and character classes.** The promotion quests (#111, #114, #118, #119 and
  others) can be finished without them: a party member of the wrong class gets the
  "Honorary" award. A real promotion needs classes and statistics, which the viewer does
  not have.

## Still sprites in the dungeons of Castle Ironfist

The five dungeons of `outd3` show these as the game's pictures. Each wants a 3D model with
every clip (the `sprite-to-3d` skill). Bats (`d05`) and spiders (`t1`) have models already.

| Creatures (the three tiers) | Monster, sprite | Where |
|---|---|---|
| Thief, Burglar, Rogue | `Thief`, `thfsta` | `d03` Shadow Guild Hideout |
| Thug, Ruffian, Brigand | `FighterLeath`, `fgtfsta` | `d03`, `d06` Dragoons' Caverns |
| Fighter, Soldier, Veteran | `FighterChain`, `figcsta` | `d06` |
| Ooze, Acidic Ooze, Corrosive Ooze | `Ooze`, `oozwa` | `d06` |
| Dwarf, Dwarf Warrior, Dwarf Lord | `Dwarf`, `dwa1sta` | `d05` Snergle's Caverns: Snergle is a Dwarf Lord, and his door (event 9) calls up more |
| Ghost, Evil Spirit, Specter | `Ghost`, `gstfly` | `d11` Corlagon's Estate, also called up by event 71 |
| Skeleton, Skeleton Knight, Skeleton Lord | `Skeleton`, `skesta` | `d11`; `t1` Temple of Baa, also called up by its locked doors and chests (events 5, 6, 9, 10, 23) and by the hundred of event 52 |
| Lich, Greater Lich, Power Lich | `Lich`, `lchstd` | `d11` |
| Acolyte, Cleric, Priest of Baa | `Cleric`, `clesta` | `t1`, also called up by events 5, 6, 9, 10 and 23 |

Things the party uses that are still pictures:

- `d03`: the campfire (`CampfireOn`, event 26: an item, once).
- `t1`: the torch on the wall (`TorcH2`, event 53: 5000 gold, once).
- `t1`: the Temple Gong lying on the floor (an item, shown as its picture).

The kegs of `d05` (events 21 to 23) and the barrels already use the keg and barrel models.
Everything else the party uses in these dungeons (doors, levers, switches, chests, gold
veins, the statue, the fountain, the signs) is part of the map's own geometry.

The Temple of Baa is the slowest map to draw: about 34 ms a frame at its entrance in the
self-test, where the other dungeons take 8 to 9 ms and the towns up to 14. It has 254
lights and 382 sprites, most of them torches.

## Still sprites in Bootleg Bay and its dungeons

These creatures of `outd2` and its four dungeons are shown as the game's pictures. Each
wants a 3D model with every clip (the `sprite-to-3d` skill). The peasants placed in the
town, the Lizardmen, goblins, rats and cobras have models already.

| Creatures (the three tiers) | Monster, sprite | Where |
|---|---|---|
| Cannibal, Head Hunter, Witch Doctor | `PeasantM4`, `natmsta`; `PeasantF4`, `natfsta` | `outd2` Bootleg Bay, `t3` Temple of Tsantsa |
| Ogre, Ogre Raider, Ogre Chieftain | `Ogre`, `ogAstda` | `d04` Hall of the Fire Lord |
| Defender, Sentinel, Guardian of VARN | `Jackalman`, `jak1sta` | `d04` (one placed) |
| Novice, Initiate, Master Monk | `Monk`, `mnk1sta` | `t2` Temple of the Fist, `t4` Temple of the Sun |

## Maps not built, by the quests they block

| Map | Quests |
|---|---|
| `outb1` Kriegspire | #113 (via `zdwj02`), #120, #144, #219; the entrances to `t7`, `cd3`, `zdwj02` |
| `outc3` Mire of the Damned | #124, #204, #219; the entrances to `cd2`, `zddb01` |
| `oracle` Oracle of Enroth | #96, #162–#166, #235 |
| `d17` Lair of the Wolf | #141, #143 |
| `t7` Superior Temple of Baa | #200, #201 |
| `cd3` Castle Kriegspire | #144, #165 |
| `cd2` Castle Darkmoor | #164, #204 |
| `outa1` Sweet Water, `outb3` Dragonsand | #219; `outb3` also #166 (`pyramid`) |
| `t5`, `t6`, `t8`, `d10`, `d13`, `d14`, `d15`, `d16`, `cd1`, `pyramid`, `sewer`, `zdwj02`, `zddb01` | one quest each, listed above |

Nine unbuilt dungeons have their entrance on a town that is built: `oracle`, `t5`, `d10`
and `d14` on `outc2` Free Haven, `d13` and `d16` on `outd1` Silver Cove, `t8` and `d17` on
`outb2` Blackshire, and `d15` on `outc1` Frozen Highlands. Building them is the cheapest
next step. As far as the scripts show, they would open quests #115, #121, #131, #136, #137
and #141, and the Oracle #96 and #235, without what creatures carry, SpeakNPC or resting.
