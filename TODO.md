# TODO

# Missing Features

What keeps each quest of the game's quest table (`quests.txt`, the 52 bits with a quest
text) from being solved in the viewer. Traced from the game's own data: who gives the quest
and who takes it back (the dialogue script `global.evt` and the people's topics), what that
person's script checks before it clears the quest (an item, a rescued person, a flag), and
where that comes from (a chest, the ground, a map's script, or nothing in the files, which
means a creature carries it). Every map of the game is built, the 67 that MapStats lists,
and the party walks from one outdoor map into the next over their edges, as in the game.

## Quests

Every quest given in New Sorpigal, Castle Ironfist, Mist and Bootleg Bay has a scenario in
`tests/quests_test.gd`. Those that cannot be solved yet are in its `BLOCKED` list, with
the first thing in the way below; `make quests` checks that each stops exactly there.

### Solvable, proven by `make quests`

- Quest #81 (show Sulman's letter to Andover Potbello)
- Quest #82 (bring the letter to Wilbur Humphrey)
- Quest #83 (the Goblinwatch combination)
- Quest #84 (the Chime of Harmony from the Temple of Baa)
- Quest #86 (Lord Kilburn's Shield from Blackshire: on foot from Castle Ironfist to Free
  Haven over the edges of Castle Ironfist and Bootleg Bay, then by coach)
- Quest #111 (drink from the Fountain of Magic in Bootleg Bay, for Albert Newton)
- Quest #125 (the Enemies List from the Silver Helm Outpost, for the Constable of Mist)
- Quest #126 (the candelabra from the Abandoned Temple)
- Quest #128 (Andrew Besper's harp from the Dragoons' Caverns)
- Quest #134 (destroy the evil crystal in the Temple of the Fist, for Winston Schezar)
- Quest #138 (rescue Sharry from the Shadow Guild Hideout)
- Quest #139 (rescue Angela from the Abandoned Temple)

### Every map built, not yet proven

These need nothing the viewer lacks, as far as the scripts show. Bootleg Bay is reached
by ship: the Zephyr from Castle Ironfist or the Adventure from the Misty Islands. Free
Haven is first reached on foot (the quest test of #86 shows the way), and from there by
coach or ship.

- Quests #107 (the Sacred Chalice, for Temple Stone in Free Haven; it is in the cabinet of
  `t4`, event 13), #114 (Chadwick's nomination, Osric Temper and Chadwick Blackpoole in
  Free Haven), #122 (reset the Dragon Towers of `oute3`, `oute2`, `outd1`, `outc2`, `outb2`
  and `outc1`) and #140 (Sherell, for Carlo Tormini in Free Haven; she joins on the floor
  of event 30 in `t3`) go through Free Haven. They have no test yet.
- Quest #120 (end winter for Lord Stromgard): Stromgard in `outc1` Frozen Highlands gives
  it (event 87); the Hermit on the Mountain, in the Hermit's Hut of `outb1` Kriegspire,
  sends the party back (event 96), and Stromgard ends it (event 89).
- Quest #219 (Twillen's statuettes): Twillen in `outb2` Blackshire gives it (event 351);
  the statuettes are in chest 7 of Blackshire (event 73), and each goes on its pedestal
  in `outa1` Sweet Water, `outb1` Kriegspire, `outb3` Dragonsand, `outc3` Mire of the
  Damned and `outd2` Bootleg Bay.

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

### Through maps built last, no test yet

The maps these quests go through were the last to be built; as far as the scripts show,
nothing else stands in their way unless said. They have no test yet.

- Quest #98 (capture the Prince of Thieves): the prince is in `sewer` Free Haven Sewer
  (event 8); Lord Anthony Stone is in `outc1` Frozen Highlands.
- Quest #113 (destroy the Devil's Outpost) goes through `zdwj02` Devil Outpost (entrance
  on `outb1` Kriegspire); Osric Temper is in `outc2` Free Haven. The Devil Plans are in
  no chest: a creature carries them (see Features: what creatures carry).
- Quest #115 (defeat the Warlord): the Discharge Papers are in chest 11 of `d16`
  Warlord's Fortress (entrances on `outd1` and `outc2`).
- Quest #116 (fix the prices of all 9 stables): Lady Fleise is in `outd1` Silver Cove.
  The flag it checks (bit 117, "visited all the stables") is set by no script (see
  Features: the game's own code).
- Quest #119 (Altar of the Moon): the altar is in `t5` Temple of the Moon (event 27;
  entrance on `outc2`), Lady Fleise in `outd1`. It also needs SpeakNPC (see Features).
  The party can wait for midnight on the Rest screen.
- Quest #121 (the Dragon Tower keys): the keys are in chest 5 of `d15` Icewind Keep
  (entrance on `outc1`).
- Quest #129 (Ethric's skull): Ethric carries it, in `d14` Tomb of Ethric the Mad
  (entrance on `outc2`, where Gabriel Cartman is). It needs what creatures carry.
- Quest #131 (deface the Monolith's altar): the altar is in `d13` The Monolith (event 24;
  entrance on `outd1`).
- Quest #136 (rescue Emmanuel): he is in `t8` Temple of the Snake (event 25; entrance on
  `outb2`).
- Quest #137 (the lost artifact, Mordred): it is in chest 10 of `d10` Dragoons' Keep
  (entrance on `outc2`).
- Quest #141 (destroy the werewolves' altar): the altar is in `d17` Lair of the Wolf
  (event 54; entrance on `outb2`).
- Quest #143 (the Pearl of Putrescence for the Ghost of Balthasar) goes through `d17`. The
  pearl is in no chest (a creature carries it), and the ghost only speaks through
  SpeakNPC. It needs what creatures carry and SpeakNPC.
- Quest #144 (the jewelled egg): it is in chest 2 of `cd3` Castle Kriegspire (entrance on
  `outb1` Kriegspire, where Emil Lime is).
- Quests #162, #163, #164, #165 (the four memory crystals) go through `oracle` Oracle of
  Enroth, `t6` Supreme Temple of Baa, `cd1` Castle Alamos, `cd2` Castle Darkmoor and `cd3`
  Castle Kriegspire. The Oracle has no way in yet (see #96).
- Quest #166 (the Control Cube) goes through `pyramid` Tomb of VARN (chest 1; entrance on
  `outb3` Dragonsand) and `oracle`.
- Quest #204 (destroy the Book of Liches): the book is in `cd2` Castle Darkmoor (event 34;
  entrance on `outc3` Mire of the Damned, where Terry Ros is).
- Quest #235 (Arcane Magic from Archibald): the Oracle gives it (event 77), and Archibald
  is in the King's Library in `outd3`. The Oracle has no way in yet (see #96).

### Blocked by a missing feature only

- Quest #96 (the Third Eye) lacks a way into `oracle` Oracle of Enroth: the eye is in the
  well of `outd3` (event 231), but Nicolai only offers the quest after the Oracle has
  spoken (event 77). Event 153 of `outc2` Free Haven leads in (MoveToMap to `Oracle.Blv`,
  house 170), but no face or decoration of the map starts it, while faces start events 150
  to 152 beside it. Its test walks to Free Haven and stops there.
- Quests #200 (a cure for Slicker Silvertongue) and #201 (the letter to the High Council,
  after #200) lack what creatures carry. The Letter from Zenofex is in chest 7 of `t7`
  Superior Temple of Baa (entrance on `outb1` Kriegspire), which opens only for the High
  Cleric's Key (item 567) and the High Sorcerer's Key (item 492), and takes them (event
  40); no chest or script gives them. The test of #200 walks to Free Haven as #86 does,
  goes by coach to Kriegspire and into the temple, and stops there. Its bot finds no way
  to that chest yet either.
- Quest #89 (slay Longfang Witherhide) lacks what creatures carry. The Dragon Claw is in no chest:
  Longfang carries it, in `zddb01` Dragon's Lair (its entrance on `outc3` Mire of the
  Damned).
- Quest #124 (kill Snergle) lacks what creatures carry: Snergle, in `d05` Snergle's
  Caverns, carries the axe. Avinril Smythers in `outc3` Mire of the Damned is built.
- Quest #105 (Stonecutter and Carpenter for Temple Stone) lacks hiring by profession (see
  Features). Its maps, `outc1` Frozen Highlands and `outc2` Free Haven (Temple Stone,
  event 19), are built.
- Quest #118 (Altar of the Sun) lacks SpeakNPC (see Features). The altar and Lady Fleise
  are in `outd1` Silver Cove, which is built; the altar answers on days 76, 161, 247 and
  329 of the year, which the party reaches by waiting on the Rest screen.
- Quest #90 (entertain Nicolai) and quest #95 (find him and bring him back) lack event
  20: Nicolai slips away "while you were resting", and the game's own code starts that
  event, not a script (see Features). #95 also lacks hired people as the game keeps them
  (see Features): at the Circus he cannot be talked to. The Circus (house 166) stands in
  `outb2` Blackshire and the other circus towns on given days of the year.
- Quest #130 (the spider queen's heart) lacks what creatures carry, although its maps are
  built. The heart is in no chest: the Queen Spider in `d02` Abandoned Temple carries it.
  The party can fight her now, but her body gives nothing.
- Quest #145 (unward the Fire Lord's doors) lacks SpeakNPC (see Features): the Lord of
  Fire gives the quest and takes it back only through it. The Hall of the Fire Lord
  (`d04`) is built: its two wards each take an Amber (item 482) once quest bit 41 is set.

## Features


- **Walking on without food.** The party walks from one outdoor map into the next and
  eats a food a day on the way, but a party without enough food does not become Weak,
  as it does in the game (0x42c0d1; docs/FORMATS.md, Travel on foot).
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
  equality, as the game does. The Rest screen rests and waits as the game does (R, or
  the frame's tent), and the quest runner waits on it for a route's day, as a player
  does. The Calendar shows the date (T). The Rest screen has no encounters breaking a
  rest, nobody shown asleep, no hirelings lowering the food, and no creatures sent back
  when more than four hours pass at once (issue #52). Missing besides: the light and the
  sky of the hour; opening hours; and maps refilling after their "Refil Days".
- **What the game does in its own code.** Two quest steps are in no script: bit 117
  ("visited all the stables", #116), and event 20 (Nicolai leaves while the party rests,
  #95). Both have to be found in `MM6.exe`.
- **Promotions and character classes.** The promotion quests (#111, #114, #118, #119 and
  others) can be finished without them: a party member of the wrong class gets the
  "Honorary" award. A real promotion needs classes and statistics, which the viewer does
  not have.

## Creatures to make in HD: Castle Ironfist and its dungeons

What the coverage report of the `sprite-to-3d` skill lists as not an HD model yet
(`coverage.py outd3`; issue #54). Each wants an HD model with a rig and all six clips. An old
model is redone, rig and clips included. Bodies the rigging service cannot take (Bat, Cobra,
Ghost, Ooze, Spider, Blood Sucker) wait for a rig built by hand, which the skill cannot make yet.

| Creatures (the three tiers) | Kind | Shown as | Where |
|---|---|---|---|
| Acolyte, Cleric, Priest of Baa | `Cleric` | still a sprite | `t1` Temple of Baa, also called up by events 5, 6, 9, 10 and 23 |
| Ghost, Evil Spirit, Specter | `Ghost` | still a sprite | `d11` Corlagon's Estate, also called up by event 71 |
| Lich, Greater Lich, Power Lich | `Lich` | still a sprite | `d11` |
| Ooze, Acidic Ooze, Corrosive Ooze | `Ooze` | still a sprite | `d06` Dragoons' Caverns |
| Thief, Burglar, Rogue | `Thief` | still a sprite | `d03` Shadow Guild Hideout |
| Bat, Giant Bat, Vampire Bat | `Bat` | old model, HD pending; no rig, so no walking, running or attack | `d05` Snergle's Caverns |
| Dwarf, Dwarf Warrior, Dwarf Lord | `Dwarf` | old model, HD pending | `d05`: Snergle is a Dwarf Lord, and his door (event 9) calls up more |
| Fighter, Soldier, Veteran | `FighterChain` | old model, HD pending | `d06` |
| Thug, Ruffian, Brigand | `FighterLeath` | old model, HD pending | `d03`, `d06` |
| Skeleton, Skeleton Knight, Skeleton Lord | `Skeleton` | old model, HD pending | `d11`; `t1`, also called up by its locked doors and chests (events 5, 6, 9, 10, 23) and by the hundred of event 52 |

The Blood Sucker of `outd3` and the Spider of `t1` are HD models, but have no rig yet, so no
walking, running or attack.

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

## Creatures to make in HD: Bootleg Bay and its dungeons

The same for `outd2` and its four dungeons (`coverage.py outd2`).

| Creatures (the three tiers) | Kind | Shown as | Where |
|---|---|---|---|
| Novice, Initiate, Master Monk | `Monk` | still a sprite | `t2` Temple of the Fist, `t4` Temple of the Sun |
| Cannibal, Head Hunter, Witch Doctor (the women) | `PeasantF4` | still a sprite | `outd2` Bootleg Bay, `t3` Temple of Tsantsa |
| Cobra, King Cobra, Queen Cobra | `Cobra` | old model, HD pending; no rig, so no walking, running or attack | `t3` |
| Defender, Sentinel, Guardian of VARN | `Jackalman` | old model, HD pending | `d04` Hall of the Fire Lord (one placed) |
| Minotaur, Minotaur Mage, Minotaur King | `Minotaur` | old model, HD pending | `t4` |
| Ogre, Ogre Raider, Ogre Chieftain | `Ogre` | old model, HD pending | `d04` |
| Cannibal, Head Hunter, Witch Doctor (the men) | `PeasantM4` | old model, HD pending | `outd2`, `t3` |
